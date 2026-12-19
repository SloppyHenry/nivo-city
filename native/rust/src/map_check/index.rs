//! Grid index over the street edges: nearest street to a point and edge pairs that cross.

use super::input::{Input, PATH, RAIL, Seg};
use std::collections::HashMap;

/// Grid spacing in m.
const CELL: f32 = 32.0;

/// One edge: segment index and the index of its first point (global).
#[derive(Clone, Copy)]
pub struct Edge {
    pub seg: usize,
    pub p: usize,
}

pub struct EdgeIndex {
    pub cells: HashMap<(i32, i32), Vec<Edge>>,
}

fn key(x: f32, z: f32) -> (i32, i32) {
    ((x / CELL).floor() as i32, (z / CELL).floor() as i32)
}

/// Which edges a query may use.
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Filter {
    /// Streets and bridges (cars).
    Drivable,
    /// Everything except rails (houses may face paths too).
    NoRail,
}

pub fn accepts(s: &Seg, f: Filter) -> bool {
    match f {
        Filter::Drivable => s.has(super::input::DRIVABLE),
        Filter::NoRail => !s.has(RAIL) && (s.has(super::input::DRIVABLE) || s.has(PATH)),
    }
}

/// Distance from p to segment a-b and the closest point.
pub fn seg_dist(p: [f32; 2], a: [f32; 3], b: [f32; 3]) -> (f32, f32) {
    let (dx, dz) = (b[0] - a[0], b[1] - a[1]);
    let l2 = dx * dx + dz * dz;
    let t = if l2 < 1e-9 {
        0.0
    } else {
        (((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l2).clamp(0.0, 1.0)
    };
    let (qx, qz) = (a[0] + dx * t, a[1] + dz * t);
    (((p[0] - qx).powi(2) + (p[1] - qz).powi(2)).sqrt(), t)
}

impl EdgeIndex {
    pub fn build(inp: &Input) -> Self {
        let mut cells: HashMap<(i32, i32), Vec<Edge>> = HashMap::new();
        for (si, s) in inp.segs.iter().enumerate() {
            if !accepts(s, Filter::NoRail) {
                continue;
            }
            for i in 0..s.count.saturating_sub(1) {
                let (a, b) = (inp.pts[s.start + i], inp.pts[s.start + i + 1]);
                let (k0, k1) = (
                    key(a[0].min(b[0]) - 1.0, a[1].min(b[1]) - 1.0),
                    key(a[0].max(b[0]) + 1.0, a[1].max(b[1]) + 1.0),
                );
                for x in k0.0..=k1.0 {
                    for z in k0.1..=k1.1 {
                        cells.entry((x, z)).or_default().push(Edge {
                            seg: si,
                            p: s.start + i,
                        });
                    }
                }
            }
        }
        EdgeIndex { cells }
    }

    /// Distance to the nearest accepted edge within `reach` m; INFINITY if none.
    pub fn nearest(&self, inp: &Input, p: [f32; 2], reach: f32, f: Filter) -> f32 {
        let (k0, k1) = (
            key(p[0] - reach, p[1] - reach),
            key(p[0] + reach, p[1] + reach),
        );
        let mut best = f32::INFINITY;
        for x in k0.0..=k1.0 {
            for z in k0.1..=k1.1 {
                let Some(list) = self.cells.get(&(x, z)) else {
                    continue;
                };
                for e in list {
                    if !accepts(&inp.segs[e.seg], f) {
                        continue;
                    }
                    let (d, _) = seg_dist(p, inp.pts[e.p], inp.pts[e.p + 1]);
                    best = best.min(d);
                }
            }
        }
        if best <= reach { best } else { f32::INFINITY }
    }

    /// true if p lies within `tol` of an accepted edge of another segment than `skip`
    /// that doesn't end in `node`.
    pub fn touches_other(&self, inp: &Input, p: [f32; 2], node: usize, tol: f32) -> bool {
        let k = key(p[0], p[1]);
        let Some(list) = self.cells.get(&k) else {
            return false;
        };
        list.iter().any(|e| {
            let s = &inp.segs[e.seg];
            s.a != node
                && s.b != node
                && accepts(s, Filter::Drivable)
                && seg_dist(p, inp.pts[e.p], inp.pts[e.p + 1]).0 < tol
        })
    }
}
