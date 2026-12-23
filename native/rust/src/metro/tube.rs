//! Bends straight kit pieces (tunnel, rails) along a track. Longer pieces are sliced first,
//! so they follow the curve; straight track takes the pieces as they are.

use super::line::{Line, Section};
use super::route::{Route, blend};
use crate::mesh_cut::soup::{Corner, Soup, split};

/// Longest straight part in a curve in m.
const SLICE: f32 = 2.0;
/// Turn (rad per m) below which a track counts as straight.
const STRAIGHT: f64 = 1e-6;
/// Pillars stand this close to the middle; everything there above `FLOOR` belongs to them.
const PILLAR: f32 = 0.6;
const FLOOR: f32 = -0.4;
/// Half length without pillars around the middle of a lane change in m.
pub const OPEN: f64 = 24.0;

/// A straight kit piece: it starts at `start` on the model's z axis and runs `len` m to -z.
pub struct Piece {
    pub soup: Soup,
    pub start: f32,
    pub len: f32,
}

pub struct Path {
    at: Vec<Section>,
}

impl Path {
    pub fn new(line: &Line, step: f64) -> Self {
        let mut at: Vec<Section> = Vec::new();
        for i in 0..line.pieces.len() {
            for q in line.sections(i, step) {
                if at.last().is_none_or(|l| q.s > l.s + 1e-6) {
                    at.push(q);
                }
            }
        }
        Self { at }
    }

    pub fn length(&self) -> f64 {
        self.at.last().map_or(0.0, |s| s.s)
    }

    pub fn at(&self, s: f64) -> Section {
        let i = self.at.partition_point(|q| q.s <= s);
        let i = i.clamp(1, self.at.len() - 1);
        blend(&self.at[i - 1], &self.at[i], s)
    }

    fn straight(&self, a: f64, b: f64) -> bool {
        let near = |q: &&Section| q.s >= a - 4.0 && q.s <= b + 4.0;
        let all: Vec<&Section> = self.at.iter().filter(near).collect();
        let grade = |w: &[&Section]| (w[1].y - w[0].y) / (w[1].s - w[0].s);
        let grades: Vec<f64> = all.windows(2).map(grade).collect();
        all.windows(2)
            .all(|w| (w[1].h - w[0].h).abs() < STRAIGHT * (w[1].s - w[0].s))
            && grades.windows(2).all(|g| (g[1] - g[0]).abs() < 1e-5)
    }
}

fn slices(p: &Piece) -> Soup {
    let mut out = Soup::default();
    let n = (p.len / SLICE).ceil().max(1.0);
    for t in p.soup.triangles() {
        let mut rest = t.to_vec();
        for i in 1..n as usize {
            let z = p.start - p.len * i as f32 / n;
            let (front, behind) = split(&rest, |c| z - c.p[2]);
            if behind.len() >= 3 {
                out.add(&behind);
            }
            rest = front;
            if rest.len() < 3 {
                break;
            }
        }
        if rest.len() >= 3 {
            out.add(&rest);
        }
    }
    out
}

fn pillar(t: &[Corner; 3]) -> bool {
    t.iter().all(|c| c.p[0].abs() < PILLAR) && t.iter().any(|c| c.p[1] > FLOOR)
}

fn place(c: &Corner, at: &Section) -> Corner {
    let (cos, sin) = (at.h.cos(), at.h.sin());
    let n = c.n.map(f64::from);
    let x = f64::from(c.p[0]);
    Corner {
        p: [
            (at.x - sin * x) as f32,
            (at.y + f64::from(c.p[1])) as f32,
            (at.z + cos * x) as f32,
        ],
        n: [
            (-sin * n[0] - cos * n[2]) as f32,
            c.n[1],
            (cos * n[0] - sin * n[2]) as f32,
        ],
        ..*c
    }
}

/// Wall lamps of a tunnel piece: beside the middle and above the rail top in m.
const LAMP: [f64; 2] = [4.4, 3.3];

/// What the light needs: distance to the rows of lamps and the way along the tunnel in m.
fn lit(c: &Corner, k: usize, piece: &Piece) -> [f32; 2] {
    let (x, y) = (f64::from(c.p[0]).abs(), f64::from(c.p[1]));
    let way = k as f64 * f64::from(piece.len) + f64::from(piece.start - c.p[2]);
    [(x - LAMP[0]).hypot(y - LAMP[1]) as f32, way as f32]
}

/// Pieces `range` of `count` that fill the whole path, stretched a little to fit. Around the
/// points `open` (xz) there are no pillars.
pub fn tube(
    path: &Path,
    piece: &Piece,
    range: std::ops::Range<usize>,
    count: usize,
    open: &[[f64; 2]],
) -> Soup {
    let len = path.length() / count.max(1) as f64;
    let straight = path.straight(range.start as f64 * len, range.end as f64 * len);
    let own = if straight {
        piece.soup.clone()
    } else {
        slices(piece)
    };
    let mut out = Soup::default();
    for k in range {
        let base = out.corners.len() as i32;
        let along = |c: &Corner| (k as f64 + f64::from((piece.start - c.p[2]) / piece.len)) * len;
        out.corners.extend(own.corners.iter().map(|c| Corner {
            uv: lit(c, k, piece),
            ..place(c, &path.at(along(c)))
        }));
        for t in own.index.as_chunks::<3>().0 {
            let tri = t.map(|i| own.corners[i as usize]);
            if pillar(&tri) && !open.is_empty() {
                let q = path.at(along(&tri[0]));
                if open.iter().any(|o| (o[0] - q.x).hypot(o[1] - q.z) < OPEN) {
                    continue;
                }
            }
            out.index.extend(t.map(|i| i + base));
        }
    }
    out
}

/// Middle of the lane changes of `route` (xz).
pub fn open_spots(route: &Route) -> Vec<[f64; 2]> {
    let middle = |r: &[f64; 2]| {
        let q = route.spot(0.5 * (r[0] + r[1]), true);
        [q.x, q.z]
    };
    route.changes.iter().map(middle).collect()
}

/// Sections along the lane on which trains change over: at the end (0) or the start (1).
pub fn change(route: &Route, which: usize) -> Vec<Section> {
    let [a, b] = route.changes[which];
    let n = (b - a).ceil().max(1.0) as usize;
    let spot = |s: f64| route.spot(s, which == 0);
    (0..=n)
        .map(|i| {
            let s = a + (b - a) * i as f64 / n as f64;
            let (p, q, r) = (spot(s - 0.1), spot(s), spot(s + 0.1));
            Section {
                x: q.x,
                z: q.z,
                h: (r.z - p.z).atan2(r.x - p.x),
                y: q.y,
                s,
            }
        })
        .collect()
}
