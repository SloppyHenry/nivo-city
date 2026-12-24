//! Boats a player drives: how they move ([`dynamics`]), what stops them ([`hull`]), where the
//! driver gets out ([`exit`]) and who may drive which boat on the server ([`fleet`]).

pub(crate) mod berth;
pub(crate) mod dynamics;
pub(crate) mod exit;
pub(crate) mod fleet;
mod fleet_node;
pub(crate) mod hull;
mod node;
#[cfg(test)]
mod tests;

use crate::water::grid::Grid;
use crate::water::query::{Sample, Scene};

pub type V2 = [f32; 2];

/// Half width and half length (m) of the hull.
pub const HALF: V2 = [1.27, 4.0];
/// How deep the keel lies below the surface (m).
pub const DRAUGHT: f32 = 0.45;
/// Height above the surface that has to fit under a bridge, driver included (m).
pub const AIR: f32 = 1.9;
/// Water a boat needs (m).
pub const DEPTH: f32 = DRAUGHT + 0.1;
/// Reach (m) from the hull for getting in, and out onto land.
pub const REACH: f32 = 3.5;

/// The ground of a map is drawn this much below its height (`TerrainMesh.SINK`).
const SINK: f32 = 0.25;

/// Water at `p` as a boat finds it. The city water has one flat level and knows no hills: where
/// the ground of the map lies over it, there is land.
pub fn water_at(water: &Scene, p: V2) -> Sample {
    let s = water.sample(p[0], p[1]);
    let f = &water.field;
    let g = Grid {
        heights: &f.heights,
        cols: f.cols,
        rows: f.rows,
        ox: f.ox,
        oz: f.oz,
        cell: f.cell,
    };
    if !s.wet() || !g.valid() {
        return s;
    }
    let ground = g.height_at(p[0], p[1]);
    if ground - SINK > s.level && water.city.at(p[0], p[1]).is_some() {
        return Sample::dry(ground);
    }
    s
}

/// Bow direction (xz) of `yaw`: 0 = +z, increasing turns left (as for cars).
pub fn bow(yaw: f32) -> V2 {
    [yaw.sin(), yaw.cos()]
}

/// World point of `l` (sideways, ahead) in the frame of a hull at `at`.
pub fn world(at: V2, yaw: f32, l: V2) -> V2 {
    let (s, c) = yaw.sin_cos();
    [at[0] + c * l[0] + s * l[1], at[1] - s * l[0] + c * l[1]]
}

/// `p` in the frame of a hull at `at`: (sideways, ahead).
pub fn local(at: V2, yaw: f32, p: V2) -> V2 {
    let (s, c) = yaw.sin_cos();
    let d = [p[0] - at[0], p[1] - at[1]];
    [c * d[0] - s * d[1], s * d[0] + c * d[1]]
}

/// Distance (m) from `p` to the hull's box, 0 inside.
pub fn distance(at: V2, yaw: f32, p: V2) -> f32 {
    let l = local(at, yaw, p);
    let d = [0, 1].map(|k| (l[k].abs() - HALF[k]).max(0.0));
    d[0].hypot(d[1])
}

/// Where a swimmer (radius `r`) at `p` ends up beside the hull; None if they are clear of it.
pub fn shove(at: V2, yaw: f32, p: V2, r: f32) -> Option<V2> {
    let l = local(at, yaw, p);
    let room = [0, 1].map(|k| HALF[k] + r - l[k].abs());
    if room[0] <= 0.0 || room[1] <= 0.0 {
        return None;
    }
    let k = usize::from(room[1] < room[0]);
    let mut out = l;
    out[k] = (HALF[k] + r) * if l[k] < 0.0 { -1.0 } else { 1.0 };
    Some(world(at, yaw, out))
}
