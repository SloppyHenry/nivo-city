//! Erosion over the whole map with the droplet and slump kernel of the erosion brush
//! (`terrain_tools::erosion`): water carves gullies down the mountains and leaves debris
//! fans at their feet, steep steps slump to the angle of repose. Runs in passes so the
//! caller can show progress; deterministic per seed and pass.

use super::params::Params;
use crate::terrain_tools::erosion::{Area, Rng, droplet, refund, thermal};
use crate::terrain_tools::grid::Field;

/// Number of passes (progress steps).
pub const PASSES: usize = 4;
/// Largest cut or fill against the relief in m.
const MAX_CHANGE: f32 = 40.0;
/// Steps of one droplet: long enough to run from a crest into the valley.
const LIFETIME: usize = 80;
/// Droplets per cell over all passes at erosion 1.0.
const PER_CELL: f32 = 0.9;
/// Slump rounds per pass.
const SLUMPS: usize = 2;

/// Runs erosion pass `k` (0..PASSES) on `h`; `base` = heights before the first pass,
/// `locked` = 1 where nothing may change (core, streets, houses).
pub fn pass(h: &mut [f32], base: &[f32], f: &Field, locked: &[u8], p: &Params, k: usize) {
    if p.erosion <= 0.0 || !f.fits(h.len()) || base.len() != h.len() {
        return;
    }
    let area = Area {
        f: *f,
        locked,
        base,
        p: (0.0, 0.0),
        radius: 0.0,
        max_change: MAX_CHANGE,
        lifetime: LIFETIME,
        map: true,
    };
    let mut rng = Rng::new(p.seed.wrapping_mul(97).wrapping_add(k as u32 * 7_919 + 13));
    let total = f.len() as f32 * PER_CELL * p.erosion / PASSES as f32;
    let mut dug = Vec::with_capacity(LIFETIME * 9);
    let (w, d) = ((f.cols - 1) as f32, (f.rows - 1) as f32);
    for _ in 0..total as usize {
        let (u, v) = (rng.next() * w, rng.next() * d);
        dug.clear();
        let left = droplet(h, &area, u, v, &mut dug);
        refund(h, &dug, left);
    }
    for _ in 0..SLUMPS {
        thermal(h, &area, 1.0, 0.0);
    }
}
