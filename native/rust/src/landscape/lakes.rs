//! Lakes: every depression of the terrain (priority flood on the real heights) that is deep
//! and large enough becomes a lake object at its spill level, so it overflows at its lowest
//! rim into a river. A lake never covers a `blocked` cell (streets and houses plus a margin):
//! touching one, its level is lowered until it lies free; only if it then gets smaller than
//! [`MIN_CELLS`] it is dropped. The cells come from the lake fill of the water tool
//! (`water::lake`), so the editor refills them the same way after loading.

use super::flow;
use crate::terrain_tools::grid::Field;
use crate::water::grid::Grid;
use crate::water::lake;

/// Least depth of the depression at its deepest point in m.
const MIN_DEPTH: f32 = 1.5;
/// Least water depth of a lowered lake in m.
const MIN_WATER: f32 = 0.5;
const MIN_CELLS: usize = 16;
const MAX_LAKES: usize = 24;
/// Largest lake in cells (same as `WaterBed.MAX_LAKE`).
pub const MAX_CELLS: usize = 40_000;
/// Level below the spill height in m.
const MARGIN: f32 = 0.15;
/// Level below the lowest blocked cell it would reach, in m.
const CLEAR: f32 = 0.1;
/// Lowering steps at most.
const TRIES: usize = 24;

pub struct Lake {
    pub seed: (f32, f32),
    pub level: f32,
    pub cells: Vec<i32>,
    /// Level was lowered below the spill (no overflow).
    pub lowered: bool,
}

/// Lakes on the heights `h` and the basin of each (lake index per cell of its depression,
/// -1 elsewhere: rivers do not start inside a basin).
pub fn find(f: &Field, h: &[f32], blocked: &[bool]) -> (Vec<Lake>, Vec<i32>) {
    let n = f.len();
    let filled = flow::route(f, h, &vec![0.0; n]).filled;
    let wet: Vec<bool> = (0..n).map(|i| filled[i] - h[i] > 0.2).collect();
    let mut seen = vec![false; n];
    let mut found: Vec<(Vec<usize>, usize, f32)> = Vec::new();
    for start in 0..n {
        if !wet[start] || seen[start] {
            continue;
        }
        let comp = component(f, &wet, &mut seen, start);
        let free = comp.iter().filter(|i| !blocked[**i]);
        let Some(&deepest) =
            free.max_by(|a, b| (filled[**a] - h[**a]).total_cmp(&(filled[**b] - h[**b])))
        else {
            continue;
        };
        if filled[deepest] - h[deepest] >= MIN_DEPTH && comp.len() >= MIN_CELLS {
            let spill = comp.iter().map(|&i| filled[i]).fold(f32::MIN, f32::max);
            found.push((comp, deepest, spill - MARGIN));
        }
    }
    found.sort_by(|a, b| b.0.len().cmp(&a.0.len()).then(a.1.cmp(&b.1)));
    let g = Grid {
        heights: h,
        cols: f.cols,
        rows: f.rows,
        ox: f.ox,
        oz: f.oz,
        cell: f.cell,
    };
    let mut lakes = Vec::new();
    let mut basin = vec![-1i32; n];
    for (comp, deepest, level) in found {
        if lakes.len() >= MAX_LAKES {
            break;
        }
        if let Some(l) = settle(f, &g, blocked, deepest, level) {
            for &i in &comp {
                basin[i] = lakes.len() as i32;
            }
            lakes.push(l);
        }
    }
    (lakes, basin)
}

/// Fills from `deepest` up to `level`, lowering the level below every blocked cell the
/// water would reach; `None` if the lake gets too small or too shallow.
pub fn settle(f: &Field, g: &Grid, blocked: &[bool], deepest: usize, level: f32) -> Option<Lake> {
    let at = ((deepest as i32) % f.cols, (deepest as i32) / f.cols);
    let bottom = g.heights[deepest];
    let mut lv = level;
    for _ in 0..TRIES {
        if lv - bottom < MIN_WATER {
            return None;
        }
        let (cells, used) = lake::fill(g, at, lv, MAX_CELLS);
        if cells.len() < MIN_CELLS {
            return None;
        }
        let hit = cells
            .iter()
            .filter(|c| blocked[**c as usize])
            .map(|c| g.heights[*c as usize])
            .fold(f32::INFINITY, f32::min);
        if hit.is_infinite() {
            return Some(Lake {
                seed: f.center(at.0, at.1),
                level: used,
                cells,
                lowered: used < level - 1e-3,
            });
        }
        lv = hit.min(used) - CLEAR;
    }
    None
}

/// Cells of the 4-connected wet area around `start`.
fn component(f: &Field, wet: &[bool], seen: &mut [bool], start: usize) -> Vec<usize> {
    let mut stack = vec![start];
    seen[start] = true;
    let mut out = Vec::new();
    while let Some(i) = stack.pop() {
        out.push(i);
        let (x, z) = ((i as i32) % f.cols, (i as i32) / f.cols);
        for (dx, dz) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
            let (nx, nz) = (x + dx, z + dz);
            if nx >= 0 && nz >= 0 && nx < f.cols && nz < f.rows {
                let j = f.idx(nx, nz);
                if wet[j] && !seen[j] {
                    seen[j] = true;
                    stack.push(j);
                }
            }
        }
    }
    out
}
