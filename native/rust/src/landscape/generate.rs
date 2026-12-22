//! The whole generator run (shape, erosion, water) without Godot types, shared by the
//! editor preview, the tests and the map tools outside the game (`native/map_mcp`).

use super::params::Params;
use super::{erode, pipeline};
use crate::terrain_tools::grid::Field;

/// Everything at once (preview, tests): heights and water.
pub(crate) fn run(
    f: &Field,
    p: &Params,
    keep: &[u8],
    ground: &[f32],
) -> (Vec<f32>, pipeline::Output) {
    let base = pipeline::shape(f, p, keep, ground);
    let mut h = base.clone();
    for k in 0..erode::PASSES {
        pipeline::erode(&mut h, &base, f, p, keep, k);
    }
    let out = pipeline::water(&h, f, p, keep);
    (h, out)
}
