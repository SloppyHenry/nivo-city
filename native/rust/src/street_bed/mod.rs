//! `StreetBedNative`: keeps the drawn terrain below all street surfaces ([`bed`]). This file
//! only converts the Godot types.

mod bed;
#[cfg(test)]
mod tests;

use bed::{Grid, P3};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct StreetBedNative;

/// Triangles of the meshes `verts` with `indices`; broken ones are left out.
fn triangles(verts: &Array<PackedVector3Array>, indices: &Array<PackedInt32Array>) -> Vec<[P3; 3]> {
    let mut out = Vec::new();
    for (points, index) in verts.iter_shared().zip(indices.iter_shared()) {
        let points = points.as_slice();
        let corner = |i: i32| {
            let v = points.get(usize::try_from(i).ok()?)?;
            Some([f64::from(v.x), f64::from(v.y), f64::from(v.z)])
        };
        for t in index.as_slice().as_chunks::<3>().0 {
            if let [Some(a), Some(b), Some(c)] = t.map(corner) {
                out.push([a, b, c]);
            }
        }
    }
    out
}

fn grid(heights: &PackedFloat32Array, corner: Vector2, step: f32) -> Option<Grid<'_>> {
    let side = (heights.len() as f64).sqrt().round() as usize;
    (side > 1 && side * side == heights.len() && step > 0.0).then(|| Grid {
        h: heights.as_slice(),
        side,
        corner: [f64::from(corner.x), f64::from(corner.y)],
        step: f64::from(step),
    })
}

#[godot_api]
impl StreetBedNative {
    /// How far (m) each point of the square grid `heights` from `corner` on has to go down for
    /// the terrain to stay `clear` below the meshes `verts`, `indices`. Streets
    /// more than `far` below the terrain run in a tunnel. Empty if `heights` is no such grid.
    #[func]
    fn drops(
        heights: PackedFloat32Array,
        corner: Vector2,
        step: f32,
        verts: Array<PackedVector3Array>,
        indices: Array<PackedInt32Array>,
        clear: f32,
        far: f32,
    ) -> PackedFloat32Array {
        let Some(g) = grid(&heights, corner, step) else {
            return PackedFloat32Array::new();
        };
        let out = g.drops(
            &triangles(&verts, &indices),
            f64::from(clear),
            f64::from(far),
        );
        PackedFloat32Array::from(out.as_slice())
    }

    /// [street area compared, area with terrain more than `least` above it (m²), x, z and height
    /// of the worst place].
    #[func]
    fn above(
        heights: PackedFloat32Array,
        corner: Vector2,
        step: f32,
        verts: Array<PackedVector3Array>,
        indices: Array<PackedInt32Array>,
        least: f32,
        far: f32,
    ) -> PackedFloat64Array {
        let Some(g) = grid(&heights, corner, step) else {
            return PackedFloat64Array::new();
        };
        let f = g.above(
            &triangles(&verts, &indices),
            f64::from(least),
            f64::from(far),
        );
        let [x, z, top] = f.worst;
        PackedFloat64Array::from([f.checked, f.above, x, z, top].as_slice())
    }
}
