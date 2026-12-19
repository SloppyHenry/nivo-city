//! Canal of the template "flat with canal": a straight channel along the main direction
//! (downhill) from edge to edge, through the town core or, if houses stand in the way,
//! moved sideways to the nearest free line.

use super::course::STEP;
use super::params::Params;
use super::relief::main_dir;
use crate::terrain_tools::grid::Field;
use crate::water::river::{FREEBOARD, RiverPoint, monotone};

const WIDTH: f32 = 14.0;
const DEPTH: f32 = 2.5;
/// Free room on both sides to the nearest house in m.
const CLEAR: f32 = 16.0;

/// Canal points (upper end first); empty if no free line was found.
pub fn build(f: &Field, h: &[f32], house: &[f32], p: &Params) -> Vec<RiverPoint> {
    let (dx, dz) = main_dir(p);
    let size = (f.cols as f32 * f.cell).max(f.rows as f32 * f.cell);
    let shifts = (0..60).flat_map(|k| [k as f32 * f.cell, -(k as f32) * f.cell]);
    for shift in shifts.skip(1) {
        let c = (p.center.0 - dz * shift, p.center.1 + dx * shift);
        let line = clip(f, c, (dx, dz), size);
        if line.len() > 20 && line.iter().all(|q| free(f, house, *q)) {
            let mut levels: Vec<f32> = line
                .iter()
                .map(|q| f.height_at(h, q.0, q.1) - FREEBOARD - 0.5)
                .collect();
            monotone(&mut levels);
            return line
                .iter()
                .zip(levels)
                .map(|(q, level)| RiverPoint {
                    x: q.0,
                    z: q.1,
                    width: WIDTH,
                    depth: DEPTH,
                    level,
                })
                .collect();
        }
    }
    Vec::new()
}

/// Points every STEP m on the line through `c` along `d`, inside the map, from the upper
/// (+d) end towards -d.
fn clip(f: &Field, c: (f32, f32), d: (f32, f32), size: f32) -> Vec<(f32, f32)> {
    let inside = |q: (f32, f32)| {
        q.0 > f.ox + f.cell
            && q.1 > f.oz + f.cell
            && q.0 < f.ox + (f.cols - 1) as f32 * f.cell
            && q.1 < f.oz + (f.rows - 1) as f32 * f.cell
    };
    let n = (size / STEP) as i32;
    (-n..=n)
        .rev()
        .map(|k| (c.0 + d.0 * k as f32 * STEP, c.1 + d.1 * k as f32 * STEP))
        .filter(|q| inside(*q))
        .collect()
}

fn free(f: &Field, house: &[f32], q: (f32, f32)) -> bool {
    let ix = (((q.0 - f.ox) / f.cell).floor() as i32).clamp(0, f.cols - 1);
    let iz = (((q.1 - f.oz) / f.cell).floor() as i32).clamp(0, f.rows - 1);
    house[f.idx(ix, iz)] >= CLEAR + WIDTH * 0.5
}
