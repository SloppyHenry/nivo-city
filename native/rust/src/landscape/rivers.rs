//! River network: cells that collect enough rain become channels; every channel is traced
//! from its source downstream until it leaves the map, reaches the sea or a lake, or joins
//! a river traced before (longest first, so the main stem is one river).

use super::flow::{Flow, OUTLET};
use crate::terrain_tools::grid::Field;
use crate::water::river::SEA;

/// Least length of a river in cells.
const MIN_CELLS: usize = 14;
/// Most rivers per map (the water set holds 256 bodies with the lakes).
const MAX_RIVERS: usize = 80;

/// Where a river ends.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum End {
    Edge = 0,
    Sea = 1,
    Lake = 2,
    River = 3,
}

/// Cell path of one river, source first, with its end.
pub struct Course {
    pub cells: Vec<usize>,
    pub end: End,
}

/// Channel threshold (upstream rain) for the river slider: more rivers, lower threshold.
pub fn threshold(total_rain: f32, rivers: f32) -> f32 {
    (total_rain * 0.02 / (0.12 + rivers * rivers)).max(150.0)
}

/// Traces all rivers. `lake[i]` = lake index, -2 on the dry rest of a lake basin (no
/// source there), -1 elsewhere; `h` the real heights.
pub fn trace(f: &Field, h: &[f32], flow: &Flow, lake: &[i32], limit: f32) -> Vec<Course> {
    let n = f.len();
    let channel: Vec<bool> = (0..n)
        .map(|i| flow.acc[i] >= limit && lake[i] == -1)
        .collect();
    let mut has_up = vec![false; n];
    for (&is_channel, &d) in channel.iter().zip(&flow.down) {
        if is_channel && d != OUTLET {
            has_up[d as usize] = true;
        }
    }
    let mut sources: Vec<usize> = (0..n).filter(|&i| channel[i] && !has_up[i]).collect();
    sources.sort_by(|a, b| flow.length[*b].cmp(&flow.length[*a]).then(a.cmp(b)));
    let mut taken = vec![false; n];
    let mut out = Vec::new();
    for s in sources {
        let c = follow(h, flow, lake, &taken, s);
        if c.cells.len() < MIN_CELLS {
            continue;
        }
        for &i in &c.cells[..c.cells.len() - 1] {
            taken[i] = true;
        }
        if let Some(&last) = c.cells.last() {
            taken[last] = c.end != End::Lake;
        }
        out.push(c);
        if out.len() >= MAX_RIVERS {
            break;
        }
    }
    out
}

fn follow(h: &[f32], flow: &Flow, lake: &[i32], taken: &[bool], s: usize) -> Course {
    let mut cells = vec![s];
    let mut cur = s;
    loop {
        let d = flow.down[cur];
        if d == OUTLET {
            let end = if h[cur] < SEA { End::Sea } else { End::Edge };
            return Course { cells, end };
        }
        let d = d as usize;
        cells.push(d);
        if taken[d] {
            return Course {
                cells,
                end: End::River,
            };
        }
        if lake[d] >= 0 {
            return Course {
                cells,
                end: End::Lake,
            };
        }
        if h[d] < SEA {
            return Course {
                cells,
                end: End::Sea,
            };
        }
        cur = d;
    }
}
