//! Harbour basins of a map in the flat city water: outlines with an even depth and upright
//! edges (quays). They lie at the level of the city water and dredge the city rivers they
//! overlap; the flow of the river stays, a basin beside it stands still.

use super::city::Hit;
use crate::water::works::shape::inside;

/// One basin: outline (x, z) and depth below the level.
pub struct Harbour {
    pts: Vec<(f32, f32)>,
    depth: f32,
    lo: (f32, f32),
    hi: (f32, f32),
}

impl Harbour {
    pub fn new(pts: Vec<(f32, f32)>, depth: f32) -> Self {
        let fold = |f: fn(f32, f32) -> f32, start: f32| {
            pts.iter()
                .fold((start, start), |a, p| (f(a.0, p.0), f(a.1, p.1)))
        };
        let (lo, hi) = (
            fold(f32::min, f32::INFINITY),
            fold(f32::max, f32::NEG_INFINITY),
        );
        Self { pts, depth, lo, hi }
    }

    fn holds(&self, x: f32, z: f32) -> bool {
        x >= self.lo.0
            && x <= self.hi.0
            && z >= self.lo.1
            && z <= self.hi.1
            && inside(&self.pts, x, z)
    }
}

/// All basins of a map and the level of the city water.
#[derive(Default)]
pub struct Harbours {
    pub list: Vec<Harbour>,
    pub level: f32,
}

impl Harbours {
    /// true if a basin lies at (x, z).
    pub fn holds(&self, x: f32, z: f32) -> bool {
        self.list.iter().any(|h| h.holds(x, z))
    }

    /// City water `hit` at (x, z) with the basins: the deepest bed counts.
    pub fn over(&self, hit: Option<Hit>, x: f32, z: f32) -> Option<Hit> {
        let depth = self
            .list
            .iter()
            .filter(|h| h.holds(x, z))
            .map(|h| h.depth)
            .fold(f32::NEG_INFINITY, f32::max);
        if depth == f32::NEG_INFINITY {
            return hit;
        }
        let mut out = hit.unwrap_or(Hit {
            level: self.level,
            bed: self.level,
            flow: (0.0, 0.0),
        });
        out.bed = out.bed.min(out.level - depth);
        Some(out)
    }
}
