//! Where water runs off: depressions filled from the map edge and the water cells inward
//! (priority flood with a tiny rise, so every land cell has a lower neighbor), D8 flow
//! direction on the filled grid and the number of cells draining through each cell.

use super::grid::Grid;
use std::cmp::Reverse;
use std::collections::BinaryHeap;

/// Rise per step across filled flats in m (keeps the flow direction defined).
pub const EPS: f32 = 1e-3;
/// Neighbor offsets; flow direction `d` (1..=8) means `DIRS[d - 1]`, 0 = no outflow.
pub const DIRS: [(i32, i32); 8] = [
    (1, 0),
    (1, 1),
    (0, 1),
    (-1, 1),
    (-1, 0),
    (-1, -1),
    (0, -1),
    (1, -1),
];

pub struct Flow {
    /// Water depth a depression would hold (filled without the rise minus ground), m.
    pub depth: Vec<f32>,
    /// Direction per cell, 0 at the map edge, on water and where nothing is lower.
    pub dir: Vec<u8>,
    /// Cells draining through the cell, the cell itself included.
    pub acc: Vec<f32>,
}

struct Key(f32);
impl PartialEq for Key {
    fn eq(&self, o: &Self) -> bool {
        self.0.total_cmp(&o.0).is_eq()
    }
}
impl Eq for Key {}
impl PartialOrd for Key {
    fn partial_cmp(&self, o: &Self) -> Option<std::cmp::Ordering> {
        Some(self.cmp(o))
    }
}
impl Ord for Key {
    fn cmp(&self, o: &Self) -> std::cmp::Ordering {
        self.0.total_cmp(&o.0)
    }
}

/// True for outlets: map edge or a water cell (`wet[i] != 0`).
fn outlet(g: &Grid, wet: &[u8], i: usize) -> bool {
    let (x, z) = ((i as i32) % g.cols, (i as i32) / g.cols);
    x == 0 || z == 0 || x == g.cols - 1 || z == g.rows - 1 || wet.get(i).is_some_and(|&w| w != 0)
}

/// Filled heights (priority flood from all outlets), rising by `eps` per step across flats.
pub fn fill(g: &Grid, wet: &[u8], eps: f32) -> Vec<f32> {
    let n = g.len();
    let mut out = g.h[..n].to_vec();
    let mut seen = vec![false; n];
    let mut heap = BinaryHeap::new();
    for (i, s) in seen.iter_mut().enumerate() {
        if outlet(g, wet, i) {
            *s = true;
            heap.push(Reverse((Key(out[i]), i)));
        }
    }
    while let Some(Reverse((Key(h), i))) = heap.pop() {
        let (x, z) = ((i as i32) % g.cols, (i as i32) / g.cols);
        for (dx, dz) in DIRS {
            let (nx, nz) = (x + dx, z + dz);
            if nx < 0 || nz < 0 || nx >= g.cols || nz >= g.rows {
                continue;
            }
            let j = g.idx(nx, nz);
            if seen[j] {
                continue;
            }
            seen[j] = true;
            out[j] = out[j].max(h + eps);
            heap.push(Reverse((Key(out[j]), j)));
        }
    }
    out
}

/// Steepest descent direction per cell on `filled` (0 for outlets and without a lower neighbor).
pub fn directions(g: &Grid, filled: &[f32], wet: &[u8]) -> Vec<u8> {
    let mut out = vec![0u8; g.len()];
    for (i, d) in out.iter_mut().enumerate() {
        if outlet(g, wet, i) {
            continue;
        }
        let (x, z) = ((i as i32) % g.cols, (i as i32) / g.cols);
        let mut best = 0.0f32;
        for (k, (dx, dz)) in DIRS.iter().enumerate() {
            let j = g.idx(x + dx, z + dz);
            let run = if dx * dz == 0 {
                1.0
            } else {
                std::f32::consts::SQRT_2
            };
            let drop = (filled[i] - filled[j]) / run;
            if drop > best {
                best = drop;
                *d = k as u8 + 1;
            }
        }
    }
    out
}

/// Cells draining through each cell (high to low along the filled heights).
pub fn accumulate(g: &Grid, filled: &[f32], dir: &[u8]) -> Vec<f32> {
    let n = g.len();
    let mut order: Vec<usize> = (0..n).collect();
    order.sort_unstable_by(|&a, &b| filled[b].total_cmp(&filled[a]));
    let mut acc = vec![1.0f32; n];
    for i in order {
        if dir[i] == 0 {
            continue;
        }
        let (dx, dz) = DIRS[dir[i] as usize - 1];
        let j = g.idx((i as i32) % g.cols + dx, (i as i32) / g.cols + dz);
        acc[j] += acc[i];
    }
    acc
}

pub fn run(g: &Grid, wet: &[u8]) -> Flow {
    let filled = fill(g, wet, EPS);
    let depth = fill(g, wet, 0.0)
        .iter()
        .zip(g.h)
        .map(|(f, h)| f - h)
        .collect();
    let dir = directions(g, &filled, wet);
    let acc = accumulate(g, &filled, &dir);
    Flow { depth, dir, acc }
}

/// Four bytes per cell for the overlay: amount (log scale of all cells), direction,
/// depression depth (0…`sink_max` m), water flag.
pub fn pack(g: &Grid, f: &Flow, wet: &[u8], sink_max: f32) -> Vec<u8> {
    let n = g.len();
    let top = (n.max(2) as f32).ln();
    let mut out = Vec::with_capacity(n * 4);
    for i in 0..n {
        let amount = (f.acc[i].max(1.0).ln() / top).clamp(0.0, 1.0);
        let d = f.depth[i];
        let sink = if d > 0.01 {
            (d / sink_max.max(0.01)).clamp(1.0 / 255.0, 1.0)
        } else {
            0.0
        };
        let w = wet.get(i).is_some_and(|&w| w != 0);
        out.extend_from_slice(&[
            (amount * 255.0).round() as u8,
            f.dir[i],
            (sink * 255.0).round() as u8,
            if w { 255 } else { 0 },
        ]);
    }
    out
}
