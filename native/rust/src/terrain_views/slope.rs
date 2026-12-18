//! Terrain grade per cell (rise over run, central differences) and its stage.

use super::grid::{Grid, Rect};

/// Grade of cell (ix, iz): length of the height gradient (m per m). At the edge the
/// one-sided difference is used.
pub fn grade(g: &Grid, ix: i32, iz: i32) -> f32 {
    let d = |a: i32, b: i32, n: i32| -> f32 { ((b.min(n - 1)) - (a.max(0))).max(1) as f32 };
    let dx = (g.at(ix + 1, iz) - g.at(ix - 1, iz)) / (d(ix - 1, ix + 1, g.cols) * g.cell);
    let dz = (g.at(ix, iz + 1) - g.at(ix, iz - 1)) / (d(iz - 1, iz + 1, g.rows) * g.cell);
    (dx * dx + dz * dz).sqrt()
}

/// Stage of a grade: number of `limits` (ascending) it reaches.
pub fn stage(grade: f32, limits: &[f32]) -> u8 {
    limits.iter().filter(|&&l| grade >= l).count() as u8
}

/// Stage per cell of `r` (row by row, `r.w() * r.h()` values).
pub fn stages(g: &Grid, r: Rect, limits: &[f32]) -> Vec<u8> {
    let r = g.clip(r);
    let mut out = Vec::with_capacity((r.w() * r.h()) as usize);
    for iz in r.z0..r.z1 {
        for ix in r.x0..r.x1 {
            out.push(stage(grade(g, ix, iz), limits));
        }
    }
    out
}
