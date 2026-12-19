//! Lakes: depressions that the priority flood had to fill (deep and large enough, away from
//! the town) become lake objects at their spill level; the cells come from the lake fill of
//! the water tool (`water::lake`), so the editor refills them the same way after loading.

use super::flow::Flow;
use crate::terrain_tools::grid::Field;
use crate::water::grid::Grid;
use crate::water::lake;

/// Least depth of a lake at its deepest point in m.
const MIN_DEPTH: f32 = 1.5;
const MIN_CELLS: usize = 16;
const MAX_LAKES: usize = 24;
/// Largest lake in cells (same as `WaterBed.MAX_LAKE`).
pub const MAX_CELLS: usize = 40_000;
/// Level below the spill height in m.
const MARGIN: f32 = 0.15;

pub struct Lake {
    pub seed: (f32, f32),
    pub level: f32,
    pub cells: Vec<i32>,
}

/// Lakes on the heights `h`; no lake reaches a `blocked` cell (town, streets, houses).
pub fn find(f: &Field, h: &[f32], flow: &Flow, blocked: &[bool]) -> Vec<Lake> {
    let n = f.len();
    let wet: Vec<bool> = (0..n).map(|i| flow.filled[i] - h[i] > 0.2).collect();
    let mut seen = vec![false; n];
    let mut found: Vec<(usize, usize, f32)> = Vec::new();
    for start in 0..n {
        if !wet[start] || seen[start] {
            continue;
        }
        let comp = component(f, &wet, &mut seen, start);
        let deepest = *comp
            .iter()
            .max_by(|a, b| (flow.filled[**a] - h[**a]).total_cmp(&(flow.filled[**b] - h[**b])))
            .unwrap_or(&start);
        let depth = flow.filled[deepest] - h[deepest];
        let touches = comp.iter().any(|&i| near_blocked(f, blocked, i));
        if depth >= MIN_DEPTH && comp.len() >= MIN_CELLS && !touches {
            let level = comp
                .iter()
                .map(|&i| flow.filled[i])
                .fold(f32::MIN, f32::max);
            found.push((comp.len(), deepest, level - MARGIN));
        }
    }
    found.sort_by(|a, b| b.0.cmp(&a.0).then(a.1.cmp(&b.1)));
    let g = Grid {
        heights: h,
        cols: f.cols,
        rows: f.rows,
        ox: f.ox,
        oz: f.oz,
        cell: f.cell,
    };
    let mut out = Vec::new();
    for (_, deepest, level) in found.into_iter().take(MAX_LAKES) {
        let at = ((deepest as i32) % f.cols, (deepest as i32) / f.cols);
        let (cells, lv) = lake::fill(&g, at, level, MAX_CELLS);
        if cells.len() >= MIN_CELLS && !cells.iter().any(|c| blocked[*c as usize]) {
            out.push(Lake {
                seed: f.center(at.0, at.1),
                level: lv,
                cells,
            });
        }
    }
    out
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

fn near_blocked(f: &Field, blocked: &[bool], i: usize) -> bool {
    let (x, z) = ((i as i32) % f.cols, (i as i32) / f.cols);
    (-1..=1).any(|dz| {
        (-1..=1).any(|dx| {
            let (nx, nz) = (x + dx, z + dz);
            nx >= 0 && nz >= 0 && nx < f.cols && nz < f.rows && blocked[f.idx(nx, nz)]
        })
    })
}
