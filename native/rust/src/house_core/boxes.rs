//! Picks few large boxes out of the solid cells: every box stands on the ground.

use super::V;
use super::voxels::Grid;

/// A core this many cells wide and high at least; smaller ones hide next to nothing.
const LEAST: usize = 3;
/// A floor slab of up to this many cells below the first free one counts as solid.
const SLAB: usize = 2;

/// Rectangle of columns x0..x1, z0..z1 (end exclusive), solid up to layer `top`.
#[derive(Clone, Copy)]
struct Block {
    x: [usize; 2],
    z: [usize; 2],
    top: usize,
}

impl Block {
    fn volume(&self) -> usize {
        (self.x[1] - self.x[0]) * (self.z[1] - self.z[0]) * self.top
    }
}

pub fn pick(grid: &Grid, solid: &[bool], max: usize) -> Vec<[V; 2]> {
    let mut tops = columns(grid, solid);
    let mut out = Vec::new();
    while out.len() < max {
        let Some(b) = largest(grid, &tops) else { break };
        for z in b.z[0]..b.z[1] {
            for x in b.x[0]..b.x[1] {
                tops[z * grid.n[0] + x] = 0;
            }
        }
        out.push([
            grid.corner([b.x[0], 0, b.z[0]]),
            grid.corner([b.x[1], b.top, b.z[1]]),
        ]);
    }
    out
}

/// Height in cells up to which each column is solid without a gap.
fn columns(grid: &Grid, solid: &[bool]) -> Vec<usize> {
    let [nx, ny, nz] = grid.n;
    let mut out = vec![0; nx * nz];
    for z in 0..nz {
        for x in 0..nx {
            let is = |y: usize| y < ny && solid[grid.at(x, y, z)];
            if let Some(from) = (0..=SLAB).find(|y| is(*y)) {
                out[z * nx + x] = (from..=ny).find(|y| !is(*y)).unwrap_or(ny);
            }
        }
    }
    out
}

fn largest(grid: &Grid, tops: &[usize]) -> Option<Block> {
    let mut levels = tops.to_vec();
    levels.sort_unstable();
    levels.dedup();
    levels
        .into_iter()
        .filter(|h| *h >= LEAST)
        .filter_map(|h| widest(grid, tops, h))
        .max_by_key(Block::volume)
}

/// Largest rectangle of columns that are at least `top` high (histogram per row).
fn widest(grid: &Grid, tops: &[usize], top: usize) -> Option<Block> {
    let [nx, _, nz] = grid.n;
    let mut depth = vec![0; nx + 1]; // the last one stays 0 and closes every rectangle
    let mut best: Option<Block> = None;
    for z in 0..nz {
        for (x, d) in depth.iter_mut().take(nx).enumerate() {
            *d = if tops[z * nx + x] >= top { *d + 1 } else { 0 };
        }
        let mut stack: Vec<(usize, usize)> = Vec::new();
        for (x, d) in depth.iter().enumerate() {
            let mut from = x;
            while let Some((start, deep)) = stack.pop_if(|s| s.1 >= *d) {
                from = start;
                let b = Block {
                    x: [start, x],
                    z: [z + 1 - deep, z + 1],
                    top,
                };
                let wide = x - start >= LEAST && deep >= LEAST;
                if wide && best.is_none_or(|a| a.volume() < b.volume()) {
                    best = Some(b);
                }
            }
            stack.push((from, *d));
        }
    }
    best
}
