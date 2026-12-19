//! Ground type and sea cells of the generated map.

use super::noise::fbm;
use crate::terrain_tools::grid::Field;

/// Ground types (same order as `HeightField.Soil`).
const WIESE: u8 = 0;
const FELD: u8 = 1;
const WALD: u8 = 2;
const OEDLAND: u8 = 3;
/// Below this height a cell is sea (global level).
pub const SEA_CELL: f32 = -1.0;

/// (water, soil) per cell: rock on steep or high ground, forest on the slopes, fields and
/// meadows in the plain, meadow in the town core.
pub fn classify(f: &Field, h: &[f32], core: &[f32], seed: u32) -> (Vec<u8>, Vec<u8>) {
    let n = f.len();
    let mut water = vec![0u8; n];
    let mut soil = vec![WIESE; n];
    for iz in 0..f.rows {
        for ix in 0..f.cols {
            let i = f.idx(ix, iz);
            let y = h[i];
            water[i] = u8::from(y < SEA_CELL);
            if core[i] > 0.5 {
                continue;
            }
            let (x, z) = f.center(ix, iz);
            let gx = h[f.idx((ix + 1).min(f.cols - 1), iz)] - h[f.idx((ix - 1).max(0), iz)];
            let gz = h[f.idx(ix, (iz + 1).min(f.rows - 1))] - h[f.idx(ix, (iz - 1).max(0))];
            let slope = (gx * gx + gz * gz).sqrt() / (2.0 * f.cell);
            let k = fbm(x, z, seed.wrapping_add(5), 400.0, 2);
            soil[i] = if slope > 0.75 || y > 110.0 + k * 20.0 {
                OEDLAND
            } else if (y > 12.0 || slope > 0.25) && k > -0.15 {
                WALD
            } else if k > 0.2 {
                FELD
            } else {
                WIESE
            };
        }
    }
    (water, soil)
}
