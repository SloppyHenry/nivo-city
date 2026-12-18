//! Lake fill: the depression around a seed cell up to a level (priority flood).
//! If the water would run over the rim or off the map, the level is lowered to just below
//! the lowest pass.

use super::grid::Grid;
use std::cmp::Reverse;
use std::collections::BinaryHeap;

/// Margin below the pass in m.
const EPS: f32 = 0.05;
/// Attempts to lower the level.
const TRIES: usize = 12;

/// Filled cells (index row by row) and the level actually used; empty if there is no
/// depression at the seed.
pub fn fill(g: &Grid, seed: (i32, i32), level: f32, max_cells: usize) -> (Vec<i32>, f32) {
    if !g.valid() || seed.0 < 0 || seed.1 < 0 || seed.0 >= g.cols || seed.1 >= g.rows {
        return (Vec::new(), level);
    }
    let mut lv = level;
    for _ in 0..TRIES {
        match flood(g, seed, lv, max_cells) {
            Ok(cells) => return (cells, lv),
            Err(pass) => lv = pass.min(lv) - EPS,
        }
        if lv <= g.at(seed.0, seed.1) {
            break;
        }
    }
    (Vec::new(), lv)
}

/// Cells of the depression below `level` connected to the seed. Err(pass height) if the
/// water reaches the map edge or more than `max_cells` cells.
fn flood(g: &Grid, seed: (i32, i32), level: f32, max_cells: usize) -> Result<Vec<i32>, f32> {
    let n = (g.cols * g.rows) as usize;
    let mut seen = vec![false; n];
    let mut heap = BinaryHeap::new();
    let si = (seed.1 * g.cols + seed.0) as usize;
    seen[si] = true;
    heap.push(Reverse((key(g.heights[si]), si)));
    let mut out = Vec::new();
    let mut rim = f32::NEG_INFINITY;
    while let Some(Reverse((_, i))) = heap.pop() {
        let h = g.heights[i];
        if h >= level {
            break;
        }
        rim = rim.max(h);
        let (x, z) = ((i as i32) % g.cols, (i as i32) / g.cols);
        if x == 0 || z == 0 || x == g.cols - 1 || z == g.rows - 1 || out.len() >= max_cells {
            return Err(rim);
        }
        out.push(i as i32);
        for (dx, dz) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
            let j = ((z + dz) * g.cols + x + dx) as usize;
            if !seen[j] {
                seen[j] = true;
                heap.push(Reverse((key(g.heights[j]), j)));
            }
        }
    }
    out.sort_unstable();
    Ok(out)
}

/// Orderable key of a height (total order of f32).
fn key(h: f32) -> u32 {
    let b = h.to_bits();
    if b >> 31 == 1 { !b } else { b | 0x8000_0000 }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::water::grid::slope_grid;

    fn bowl() -> Vec<f32> {
        // Bowl around (128, 128): 0 m in the middle, rim 10 m at radius 80 m, pass at 6 m
        // in the east.
        slope_grid(32, 32, |x, z| {
            let r = ((x - 128.0).powi(2) + (z - 128.0).powi(2)).sqrt();
            let rim = if x > 128.0 && (z - 128.0).abs() < 12.0 {
                6.0
            } else {
                10.0
            };
            (r / 80.0 * rim).min(rim) - (r - 80.0).max(0.0) * 0.05
        })
    }

    #[test]
    fn fills_bowl_up_to_level() {
        let h = bowl();
        let g = Grid {
            heights: &h,
            cols: 32,
            rows: 32,
            ox: 0.0,
            oz: 0.0,
            cell: 8.0,
        };
        let (cells, lv) = fill(&g, (16, 16), 3.0, 10_000);
        assert_eq!(lv, 3.0);
        assert!(cells.len() > 20 && cells.len() < 300, "{}", cells.len());
        assert!(cells.iter().all(|&i| h[i as usize] < 3.0));
        let (more, _) = fill(&g, (16, 16), 5.0, 10_000);
        assert!(more.len() > cells.len(), "higher level, larger lake");
    }

    #[test]
    fn overflow_is_lowered_below_the_pass() {
        let h = bowl();
        let g = Grid {
            heights: &h,
            cols: 32,
            rows: 32,
            ox: 0.0,
            oz: 0.0,
            cell: 8.0,
        };
        let (cells, lv) = fill(&g, (16, 16), 20.0, 10_000);
        assert!(lv < 6.0 && lv > 4.0, "level just below the pass: {lv}");
        assert!(!cells.is_empty());
        assert!(cells.iter().all(|&i| h[i as usize] < lv));
    }

    #[test]
    fn slope_without_depression_gives_no_lake() {
        let h = slope_grid(16, 16, |x, _| x * 0.1);
        let g = Grid {
            heights: &h,
            cols: 16,
            rows: 16,
            ox: 0.0,
            oz: 0.0,
            cell: 8.0,
        };
        let (cells, _) = fill(&g, (8, 8), 12.0, 10_000);
        assert!(cells.is_empty());
    }
}
