//! Dam lake: the valley behind a dam line filled up to a level. The dam acts as a wall in the
//! fill (its cells count as crest height); the upstream side is the one where the valley
//! floor rises. Uses the lake fill of [`crate::water::lake`].

use crate::water::grid::Grid;
use crate::water::lake;

/// Free board between the water level and the crest in m.
pub const FREEBOARD: f32 = 1.5;
/// How far from the dam the sides are compared and the seed is placed, in m.
const PROBE: f32 = 80.0;
const SEED: f32 = 16.0;
/// Cells this close to the dam line block the water, in m.
const BLOCK: f32 = 6.0;

/// Seed point of the lake behind dam `a`–`b`: next to the lowest point of the line, on the
/// side where the ground rises (upstream).
pub fn seed(g: &Grid, a: (f32, f32), b: (f32, f32)) -> (f32, f32) {
    let (dx, dz) = (b.0 - a.0, b.1 - a.1);
    let l = (dx * dx + dz * dz).sqrt().max(1e-3);
    let (nx, nz) = (-dz / l, dx / l);
    let mut low = (a, f32::INFINITY);
    let k = (l / 4.0).ceil() as usize;
    for i in 0..=k {
        let t = i as f32 / k.max(1) as f32;
        let p = (a.0 + dx * t, a.1 + dz * t);
        let h = g.height_at(p.0, p.1);
        if h < low.1 {
            low = (p, h);
        }
    }
    let m = low.0;
    let up = g.height_at(m.0 + nx * PROBE, m.1 + nz * PROBE);
    let down = g.height_at(m.0 - nx * PROBE, m.1 - nz * PROBE);
    let s = if up >= down { 1.0 } else { -1.0 };
    (m.0 + nx * SEED * s, m.1 + nz * SEED * s)
}

/// Lake behind the dam: cells and the level used (at most crest − free board, lowered further
/// if the water would run around the dam).
pub fn fill(
    g: &Grid,
    a: (f32, f32),
    b: (f32, f32),
    crest: f32,
    level: f32,
    max_cells: usize,
) -> (Vec<i32>, f32) {
    let mut hs = g.heights.to_vec();
    for iz in 0..g.rows {
        for ix in 0..g.cols {
            let x = g.ox + (ix as f32 + 0.5) * g.cell;
            let z = g.oz + (iz as f32 + 0.5) * g.cell;
            if seg_dist(a, b, x, z) <= BLOCK.max(g.cell * 0.75) {
                let i = (iz * g.cols + ix) as usize;
                hs[i] = hs[i].max(crest);
            }
        }
    }
    let blocked = Grid { heights: &hs, ..*g };
    let s = seed(g, a, b);
    lake::fill(
        &blocked,
        blocked.cell_of(s.0, s.1),
        level.min(crest - FREEBOARD),
        max_cells,
    )
}

fn seg_dist(a: (f32, f32), b: (f32, f32), x: f32, z: f32) -> f32 {
    let (dx, dz) = (b.0 - a.0, b.1 - a.1);
    let t = (((x - a.0) * dx + (z - a.1) * dz) / (dx * dx + dz * dz).max(1e-9)).clamp(0.0, 1.0);
    ((x - a.0 - dx * t).powi(2) + (z - a.1 - dz * t).powi(2)).sqrt()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::water::grid::slope_grid;

    /// Valley along z (floor rising 0.1 m per m to the north), steep sides in x.
    fn valley() -> Vec<f32> {
        slope_grid(40, 60, |x, z| z * 0.1 + ((x - 160.0).abs() * 0.4))
    }

    #[test]
    fn dam_holds_a_lake_upstream_only() {
        let h = valley();
        let g = Grid {
            heights: &h,
            cols: 40,
            rows: 60,
            ox: 0.0,
            oz: 0.0,
            cell: 8.0,
        };
        let (a, b) = ((100.0, 200.0), (220.0, 200.0));
        let s = seed(&g, a, b);
        assert!(
            s.1 > 200.0,
            "seed upstream (north, where the floor rises): {s:?}"
        );
        let (cells, lv) = fill(&g, a, b, 40.0, 35.0, 20_000);
        assert!(!cells.is_empty(), "lake behind the dam");
        assert!((lv - 35.0).abs() < 1e-4, "level as asked: {lv}");
        for &c in &cells {
            let z = (c / 40) as f32 * 8.0 + 4.0;
            assert!(z > 196.0, "no water below the dam at z = {z}");
        }
        let (_, capped) = fill(&g, a, b, 40.0, 60.0, 20_000);
        assert!(
            capped <= 40.0 - FREEBOARD + 1e-4,
            "never above crest − free board"
        );
    }

    #[test]
    fn without_dam_the_same_level_runs_off() {
        let h = valley();
        let g = Grid {
            heights: &h,
            cols: 40,
            rows: 60,
            ox: 0.0,
            oz: 0.0,
            cell: 8.0,
        };
        let s = seed(&g, (100.0, 200.0), (220.0, 200.0));
        let (cells, _) = lake::fill(&g, g.cell_of(s.0, s.1), 35.0, 20_000);
        assert!(cells.is_empty(), "the open valley holds no lake");
    }
}
