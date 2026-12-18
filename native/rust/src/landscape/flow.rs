//! Drainage: priority flood from the map edge and the sea fills every depression just
//! enough to drain (tiny slope over flats), gives each cell its downhill neighbor and sums
//! up the rain from upstream (flow accumulation).

use crate::terrain_tools::grid::Field;
use crate::water::river::SEA;
use std::cmp::Reverse;
use std::collections::BinaryHeap;

/// No downhill neighbor: the water leaves the map or reaches the sea here.
pub const OUTLET: u32 = u32::MAX;
/// Rise per step over filled flats in m.
const EPS: f32 = 1e-3;
pub const STEPS: [(i32, i32); 8] = [
    (1, 0),
    (-1, 0),
    (0, 1),
    (0, -1),
    (1, 1),
    (-1, 1),
    (1, -1),
    (-1, -1),
];

pub struct Flow {
    /// Heights with every depression filled up to its spill level.
    pub filled: Vec<f32>,
    /// Index of the next cell downstream, [`OUTLET`] at the edge and in the sea.
    pub down: Vec<u32>,
    /// Upstream rain per cell (cells, weighted by `rain`).
    pub acc: Vec<f32>,
    /// Steps to the outlet along `down`.
    pub length: Vec<u32>,
}

/// True for cells where water leaves the map: edge or sea.
pub fn is_outlet(f: &Field, h: &[f32], i: usize) -> bool {
    let (ix, iz) = ((i as i32) % f.cols, (i as i32) / f.cols);
    ix == 0 || iz == 0 || ix == f.cols - 1 || iz == f.rows - 1 || h[i] < SEA
}

/// Routes the water over the heights `h`; `rain` = water per cell.
pub fn route(f: &Field, h: &[f32], rain: &[f32]) -> Flow {
    let n = f.len();
    let mut filled = h.to_vec();
    let mut down = vec![OUTLET; n];
    let mut seen = vec![false; n];
    let mut heap = BinaryHeap::new();
    for (i, s) in seen.iter_mut().enumerate() {
        if is_outlet(f, h, i) {
            *s = true;
            heap.push(Reverse((key(h[i]), i as u32)));
        }
    }
    let mut order = Vec::with_capacity(n);
    while let Some(Reverse((_, c))) = heap.pop() {
        let c = c as usize;
        order.push(c as u32);
        let (cx, cz) = ((c as i32) % f.cols, (c as i32) / f.cols);
        for (dx, dz) in STEPS {
            let (nx, nz) = (cx + dx, cz + dz);
            if nx < 0 || nz < 0 || nx >= f.cols || nz >= f.rows {
                continue;
            }
            let j = f.idx(nx, nz);
            if seen[j] {
                continue;
            }
            seen[j] = true;
            filled[j] = h[j].max(filled[c] + EPS);
            down[j] = c as u32;
            heap.push(Reverse((key(filled[j]), j as u32)));
        }
    }
    let mut length = vec![0u32; n];
    for &i in &order {
        let d = down[i as usize];
        if d != OUTLET {
            length[i as usize] = length[d as usize] + 1;
        }
    }
    let mut acc: Vec<f32> = rain.to_vec();
    for &i in order.iter().rev() {
        let d = down[i as usize];
        if d != OUTLET {
            acc[d as usize] += acc[i as usize];
        }
    }
    Flow {
        filled,
        down,
        acc,
        length,
    }
}

/// Orderable key of a height (total order of f32).
fn key(h: f32) -> u32 {
    let b = h.to_bits();
    if b >> 31 == 1 { !b } else { b | 0x8000_0000 }
}
