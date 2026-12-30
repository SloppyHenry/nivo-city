//! Houses of the city map: flat outlines from afar, and with a front and lit windows close up.
//! All of the height is a shift to the north, so a shader can let the houses grow. A roof never
//! reaches a street: what does not fit beside it comes out of the depth of the house.

use super::strokes::{Lift, Mesh, Pen, dist};
use crate::plan_geo::{P, closest};
use std::collections::HashMap;

/// Lower things are paving and stay flat (m).
const LOW: f32 = 1.5;
/// A front takes at most this share of the depth of its house.
const FRONT: f32 = 0.55;
/// Window grid along the front and up (m), and the size of one window.
const GRID: P = [2.6, 3.0];
const PANE: P = [1.1, 1.6];
/// Share of lit windows in percent.
const LIT: u32 = 55;
const CELL: f32 = 32.0;

/// Shift of the roof on the map (m) for a house of `high` m.
pub fn rise(high: f32) -> f32 {
    high.clamp(0.0, 150.0).powf(0.72) * 0.75
}

/// Middle line and half width of a stretch of street.
type Stretch = (P, P, f32);

/// Streets in a grid, to ask for the way to the next edge.
#[derive(Default)]
pub struct Streets {
    cells: HashMap<(i32, i32), Vec<Stretch>>,
}

impl Streets {
    pub fn add(&mut self, line: &[P], half: f32) {
        for w in line.windows(2) {
            let lo = [w[0][0].min(w[1][0]) - half, w[0][1].min(w[1][1]) - half];
            let hi = [w[0][0].max(w[1][0]) + half, w[0][1].max(w[1][1]) + half];
            for x in cell(lo[0])..=cell(hi[0]) {
                for z in cell(lo[1])..=cell(hi[1]) {
                    self.cells
                        .entry((x, z))
                        .or_default()
                        .push((w[0], w[1], half));
                }
            }
        }
    }

    fn covers(&self, p: P) -> bool {
        self.cells
            .get(&(cell(p[0]), cell(p[1])))
            .is_some_and(|l| l.iter().any(|(a, b, h)| dist(p, closest(p, *a, *b).0) < *h))
    }

    /// Free way north of `p` (m), at most `far`.
    pub fn free_north(&self, p: P, far: f32) -> f32 {
        let mut d = 0.0;
        while d < far {
            if self.covers([p[0], p[1] - d - 1.0]) {
                return d;
            }
            d += 1.0;
        }
        far
    }
}

fn cell(v: f32) -> i32 {
    (v / CELL).floor() as i32
}

/// Roof shift and squeeze of the depth for `ring`: (up, squeeze, south edge).
pub fn fit(ring: &[P], high: f32, streets: &Streets) -> (f32, f32, f32) {
    let south = ring.iter().map(|p| p[1]).fold(f32::MIN, f32::max);
    let north = ring.iter().map(|p| p[1]).fold(f32::MAX, f32::min);
    let depth = south - north;
    if high < LOW || depth < 0.5 {
        return (0.0, 0.0, south);
    }
    let want = rise(high);
    let mut free = want;
    for i in 0..ring.len() {
        let (a, b) = (ring[i], ring[(i + 1) % ring.len()]);
        let steps = (dist(a, b) / 3.0).ceil().max(1.0) as usize;
        for k in 0..steps {
            let t = k as f32 / steps as f32;
            let p = [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
            let way = streets.free_north(p, want);
            if way < want {
                // Points south of the north edge move further by their share of the squeeze.
                free = free.min(way - (p[1] - north) * FRONT).max(0.0);
            }
        }
    }
    let up = want.min(free + depth * FRONT);
    (up, ((up - free) / depth).max(0.0), south)
}

/// How the houses look.
pub struct Look {
    pub rim: [f32; 4],
    pub rim_from: f32,
    /// With fronts and windows.
    pub relief: bool,
}

/// One house for [`all`].
pub struct House {
    pub ring: Vec<P>,
    pub high: f32,
    pub color: [f32; 4],
}

/// Draws the houses from north to south, so that nearer ones stand in front.
pub fn all(mesh: &mut Mesh, mut list: Vec<House>, streets: &Streets, look: &Look) {
    for h in &mut list {
        if h.ring.len() > 1 && h.ring[0] == h.ring[h.ring.len() - 1] {
            h.ring.pop();
        }
    }
    list.retain(|h| h.ring.len() > 2);
    let south = |h: &House| h.ring.iter().map(|p| p[1]).fold(f32::MIN, f32::max);
    list.sort_by(|a, b| {
        (a.high >= LOW)
            .cmp(&(b.high >= LOW))
            .then(south(a).total_cmp(&south(b)))
    });
    for (i, h) in list.iter().enumerate() {
        let (up, squeeze, edge) = if look.relief {
            fit(&h.ring, h.high, streets)
        } else {
            (0.0, 0.0, 0.0)
        };
        let foot = Lift {
            south: edge,
            squeeze,
            up: 0.0,
            fade: 0.0,
        };
        let roof = Lift { up, ..foot };
        if up > 0.0 {
            fronts(mesh, h, foot, up, i as u32);
        }
        mesh.lift = roof;
        mesh.area(&h.ring, h.color, 0.0);
        if h.high >= LOW {
            let mut ring = h.ring.clone();
            ring.push(ring[0]);
            let pen = Pen {
                half: 0.2,
                min_px: 1.0,
                from_ppm: look.rim_from,
                color: look.rim,
            };
            mesh.line(&ring, &pen, true);
        }
        mesh.lift = Lift::default();
    }
}

/// The walls that look south, the far ones first, with their windows.
fn fronts(mesh: &mut Mesh, h: &House, foot: Lift, up: f32, seed: u32) {
    let n = h.ring.len();
    let turn = super::fill::area(&h.ring).signum();
    let mut walls: Vec<(P, P)> = (0..n)
        .map(|i| (h.ring[i], h.ring[(i + 1) % n]))
        .filter(|(a, b)| (a[0] - b[0]) * turn > 0.05)
        .collect();
    walls.sort_by(|a, b| (a.0[1] + a.1[1]).total_cmp(&(b.0[1] + b.1[1])));
    for (k, (a, b)) in walls.into_iter().enumerate() {
        let across = (b[0] - a[0]).abs() / dist(a, b).max(1e-3);
        let dim = 0.3 + 0.16 * across;
        let c = h.color;
        let wall = [c[0] * dim, c[1] * dim, c[2] * dim, c[3]];
        mesh.wall(a, b, foot, [0.0, up], wall);
        windows(mesh, (a, b), foot, up, seed.wrapping_mul(97) + k as u32);
    }
}

fn windows(mesh: &mut Mesh, (a, b): (P, P), foot: Lift, up: f32, seed: u32) {
    let len = dist(a, b);
    let (cols, rows) = ((len / GRID[0]) as u32, (up / GRID[1]) as u32);
    for i in 0..cols * rows {
        let r = noise(seed.wrapping_mul(8191).wrapping_add(i));
        if r % 100 >= LIT {
            continue;
        }
        let mid = (i % cols) as f32 + 0.5;
        let low = (i / cols) as f32 * GRID[1] + (up - rows as f32 * GRID[1]) * 0.5 + 0.7;
        let at = |t: f32| [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
        let side = PANE[0] * 0.5 / len;
        let t = mid / cols as f32;
        let warm =
            [[1.0, 0.81, 0.52], [1.0, 0.88, 0.71], [1.0, 0.74, 0.42]][(r / 128 % 3) as usize];
        let lit = Lift { fade: 1.0, ..foot };
        let color = [warm[0], warm[1], warm[2], 0.92];
        mesh.wall(at(t - side), at(t + side), lit, [low, low + PANE[1]], color);
    }
}

/// Fixed pseudo-random number, the same on every machine.
fn noise(i: u32) -> u32 {
    let mut x = i.wrapping_add(0x9e37_79b9).wrapping_mul(0x85eb_ca6b);
    x ^= x >> 13;
    x = x.wrapping_mul(0xc2b2_ae35);
    x ^ (x >> 16)
}
