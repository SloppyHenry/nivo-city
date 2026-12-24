//! Meshes of one track piece: tunnel box open at the top with rails, sleepers, pillars and
//! lamps, and the ribbon that shows the line on the street. Everything follows the same
//! cross-sections, so tunnel, rails and stations meet without gap or overlap.

use super::line::Section;

/// Color slots; the caller passes one color each in this order.
#[derive(Clone, Copy)]
pub enum Paint {
    Bed,
    Wall,
    Walk,
    Rail,
    Sleeper,
    Pillar,
    Lamp,
    Band,
}

/// Half the clear width, outer half width and wall top of the tunnel in m.
const HALF: f64 = 4.5;
const OUTER: f64 = 5.0;
const TOP: f64 = 4.2;
const BED: f64 = -0.25;
/// Track axis and half gauge in m.
const AXIS: f64 = 2.0;
const GAUGE: f64 = 0.74;

#[derive(Default)]
pub struct Mesh {
    pub points: Vec<[f32; 3]>,
    pub normals: Vec<[f32; 3]>,
    /// Color slot per vertex.
    pub paint: Vec<u8>,
    pub index: Vec<i32>,
}

/// Strips of the cross-section: from (across, up) to (across, up).
const STRIPS: [([f64; 4], Paint); 7] = [
    ([-HALF, BED, HALF, BED], Paint::Bed),
    ([-HALF, 0.95, -HALF, TOP], Paint::Wall),
    ([-OUTER, TOP, -HALF, TOP], Paint::Walk),
    ([-OUTER, -1.05, -OUTER, TOP], Paint::Wall),
    ([-HALF, 0.95, -4.0, 0.95], Paint::Walk),
    ([-4.0, BED, -4.0, 0.95], Paint::Wall),
    ([-HALF + 0.03, 2.2, -HALF + 0.03, 2.6], Paint::Band),
];

pub fn tunnel(at: &[Section]) -> Mesh {
    let mut m = Mesh::default();
    for ([x0, y0, x1, y1], paint) in STRIPS {
        m.strip(at, [x0, y0, x1, y1], paint);
        if x0 != -x1 {
            m.strip(at, [-x0, y0, -x1, y1], paint);
        }
    }
    for x in [-AXIS - GAUGE, -AXIS + GAUGE, AXIS - GAUGE, AXIS + GAUGE] {
        m.strip(at, [x - 0.04, 0.0, x + 0.04, 0.0], Paint::Rail);
        m.strip(at, [x - 0.04, BED, x - 0.04, 0.0], Paint::Rail);
        m.strip(at, [x + 0.04, BED, x + 0.04, 0.0], Paint::Rail);
    }
    each(at, 0.8, |s| {
        for x in [-AXIS, AXIS] {
            m.plate(s, [x - 1.25, x + 1.25], BED + 0.13, 0.13, Paint::Sleeper);
        }
    });
    each(at, 4.0, |s| {
        m.block(s, [-0.25, 0.25], [BED, TOP], 0.25, Paint::Pillar)
    });
    each(at, 8.0, |s| {
        m.block(s, [-HALF, -HALF + 0.12], [3.1, 3.5], 0.5, Paint::Lamp);
        m.block(s, [HALF - 0.12, HALF], [3.1, 3.5], 0.5, Paint::Lamp);
    });
    m
}

/// Rails and sleepers of a single track whose axis runs along `at`.
pub fn track(at: &[Section]) -> Mesh {
    let mut m = Mesh::default();
    for x in [-GAUGE, GAUGE] {
        m.strip(at, [x - 0.04, 0.0, x + 0.04, 0.0], Paint::Rail);
        m.strip(at, [x - 0.04, BED, x - 0.04, 0.0], Paint::Rail);
        m.strip(at, [x + 0.04, BED, x + 0.04, 0.0], Paint::Rail);
    }
    each(at, 0.8, |s| {
        m.plate(s, [-1.25, 1.25], BED + 0.13, 0.13, Paint::Sleeper);
    });
    m
}

/// Band of half width `half` at the height `y` gives.
pub fn ribbon(at: &[Section], half: f64, y: impl Fn(&Section) -> f64) -> Mesh {
    let flat: Vec<Section> = at.iter().map(|s| Section { y: y(s), ..*s }).collect();
    let mut m = Mesh::default();
    m.strip(&flat, [-half, 0.0, half, 0.0], Paint::Band);
    m
}

/// Calls `f` evenly along the piece, about every `gap` m, never on its ends.
fn each(at: &[Section], gap: f64, mut f: impl FnMut(&Section)) {
    let (Some(a), Some(b)) = (at.first(), at.last()) else {
        return;
    };
    let n = ((b.s - a.s) / gap).round().max(1.0) as usize;
    let mut j = 0;
    for i in 0..n {
        let s = a.s + (b.s - a.s) * (i as f64 + 0.5) / n as f64;
        while j + 2 < at.len() && at[j + 1].s < s {
            j += 1;
        }
        let (p, q) = (&at[j], &at[(j + 1).min(at.len() - 1)]);
        let t = ((s - p.s) / (q.s - p.s).max(1e-9)).clamp(0.0, 1.0);
        f(&Section {
            x: p.x + (q.x - p.x) * t,
            z: p.z + (q.z - p.z) * t,
            h: p.h + crate::alignment::fit::wrap(q.h - p.h) * t,
            y: p.y + (q.y - p.y) * t,
            s,
        });
    }
}

/// World position `across` (right of the heading) and `up` from section `s`, `along` ahead.
fn place(s: &Section, across: f64, up: f64, along: f64) -> [f32; 3] {
    let (c, n) = (s.h.cos(), s.h.sin());
    [
        (s.x - n * across + c * along) as f32,
        (s.y + up) as f32,
        (s.z + c * across + n * along) as f32,
    ]
}

fn turn(s: &Section, across: f64, up: f64, along: f64) -> [f32; 3] {
    let (c, n) = (s.h.cos(), s.h.sin());
    [
        (-n * across + c * along) as f32,
        up as f32,
        (c * across + n * along) as f32,
    ]
}

impl Mesh {
    fn vertex(&mut self, p: [f32; 3], n: [f32; 3], paint: Paint) {
        self.points.push(p);
        self.normals.push(n);
        self.paint.push(paint as u8);
    }

    fn quad(&mut self, first: i32, other: i32) {
        let (a, b, c, d) = (first, first + 1, other, other + 1);
        self.index.extend([a, b, c, b, d, c]);
    }

    /// Sweeps one line of the cross-section along all sections.
    fn strip(&mut self, at: &[Section], [x0, y0, x1, y1]: [f64; 4], paint: Paint) {
        // Flat lines face up, upright ones face the middle (outer wall: outward).
        let (nx, ny) = if y0 == y1 {
            (0.0, 1.0)
        } else if x0.abs() >= OUTER {
            (x0.signum(), 0.0)
        } else {
            (-x0.signum(), 0.0)
        };
        for (i, s) in at.iter().enumerate() {
            let base = self.points.len() as i32;
            let n = turn(s, nx, ny, 0.0);
            self.vertex(place(s, x0, y0, 0.0), n, paint);
            self.vertex(place(s, x1, y1, 0.0), n, paint);
            if i > 0 {
                self.quad(base - 2, base);
            }
        }
    }

    /// Flat top `half` m long to both sides of `s`; enough for the many small sleepers.
    fn plate(&mut self, s: &Section, x: [f64; 2], y: f64, half: f64, paint: Paint) {
        let base = self.points.len() as i32;
        for (across, along) in [(x[0], -half), (x[1], -half), (x[0], half), (x[1], half)] {
            self.vertex(place(s, across, y, along), [0.0, 1.0, 0.0], paint);
        }
        self.quad(base, base + 2);
    }

    /// Box without bottom, `half` m long to both sides of `s`.
    fn block(&mut self, s: &Section, x: [f64; 2], y: [f64; 2], half: f64, paint: Paint) {
        let (l, t) = (half, y[1]);
        let sides = [
            (
                [x[0], t, -l],
                [x[1], t, -l],
                [x[0], t, l],
                [x[1], t, l],
                [0.0, 1.0, 0.0],
            ),
            (
                [x[0], y[0], -l],
                [x[0], t, -l],
                [x[0], y[0], l],
                [x[0], t, l],
                [-1.0, 0.0, 0.0],
            ),
            (
                [x[1], y[0], -l],
                [x[1], t, -l],
                [x[1], y[0], l],
                [x[1], t, l],
                [1.0, 0.0, 0.0],
            ),
            (
                [x[0], y[0], -l],
                [x[0], t, -l],
                [x[1], y[0], -l],
                [x[1], t, -l],
                [0.0, 0.0, -1.0],
            ),
            (
                [x[0], y[0], l],
                [x[0], t, l],
                [x[1], y[0], l],
                [x[1], t, l],
                [0.0, 0.0, 1.0],
            ),
        ];
        for (a, b, c, d, n) in sides {
            let base = self.points.len() as i32;
            let n = turn(s, n[0], n[1], n[2]);
            for p in [a, b, c, d] {
                self.vertex(place(s, p[0], p[1], p[2]), n, paint);
            }
            self.quad(base, base + 2);
        }
    }
}
