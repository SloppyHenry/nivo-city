//! The street surfaces as built (roadway, sidewalk, median, square paving), for everything
//! that is put beside them: houses, trees, furniture, stands, starts and grass. The street
//! bands alone miss turning circles, rounded corners and the rims of squares.

pub(crate) mod cover;
#[cfg(test)]
mod tests;

use cover::{Cover, P};
use godot::prelude::*;

pub(crate) fn points(poly: &PackedVector2Array) -> Vec<P> {
    poly.as_slice().iter().map(|v| [v.x, v.y]).collect()
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct StreetCoverNative {
    pub(crate) cover: Cover,
}

#[godot_api]
impl StreetCoverNative {
    /// Triangles of `layer` (0 roadway, 1 sidewalk, 2 median, 3 square paving).
    #[func]
    fn add(&mut self, layer: u8, verts: PackedVector3Array, indices: PackedInt32Array) {
        let v = verts.as_slice();
        for t in indices.as_slice().as_chunks::<3>().0 {
            let Some(c) = t
                .iter()
                .map(|&i| v.get(i as usize).copied())
                .collect::<Option<Vec<Vector3>>>()
            else {
                continue;
            };
            self.cover.add(
                layer,
                [[c[0].x, c[0].z], [c[1].x, c[1].z], [c[2].x, c[2].z]],
                [c[0].y, c[1].y, c[2].y],
            );
        }
    }

    #[func]
    fn count(&self) -> i64 {
        self.cover.len() as i64
    }

    /// Area (m²) of `poly` standing at height `y` on `layer`.
    #[func]
    fn overlap(&self, layer: u8, poly: PackedVector2Array, y: f32) -> f32 {
        self.cover.overlap(layer, &points(&poly), y)
    }

    /// Does a round thing of radius `r` at `at` touch `layer`?
    #[func]
    fn touches(&self, layer: u8, at: Vector3, r: f32) -> bool {
        self.cover.touches(layer, [at.x, at.z], r, at.y)
    }

    /// Height of `layer` at `at` (its level); NAN beside it.
    #[func]
    fn height(&self, layer: u8, at: Vector3) -> f32 {
        self.cover
            .height(layer, [at.x, at.z], at.y)
            .unwrap_or(f32::NAN)
    }
}
