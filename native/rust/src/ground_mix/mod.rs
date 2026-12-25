//! Where the terrain shows meadow (`GroundMixNative`): the same rule as `ground_shares` in
//! `terrain_shares.gdshaderinc`, for everything on the CPU that has to match the picture, first
//! of all the grass. Change both together; `tests/unit/test_ground_mix.gd` watches the shader.

mod shares;
#[cfg(test)]
mod tests;

use godot::prelude::*;
use shares::{Map, Spot};

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct GroundMixNative {
    map: Map,
}

#[godot_api]
impl GroundMixNative {
    /// Noise of the shader: red channel, `size`² bytes.
    #[func]
    fn set_noise(&mut self, bytes: PackedByteArray, size: i32) {
        self.map.noise = bytes.to_vec();
        self.map.noise_size = size.max(0) as usize;
    }

    /// Ground kinds and nearness as in the textures; `rect` = xz of the corner and size in m.
    #[func]
    fn set_map(
        &mut self,
        soil: PackedByteArray,
        soil_size: Vector2i,
        near: PackedByteArray,
        near_size: Vector2i,
        rect: Vector4,
    ) {
        self.map.soil = soil.to_vec();
        self.map.soil_size = [soil_size.x.max(0) as usize, soil_size.y.max(0) as usize];
        self.map.near = near.to_vec();
        self.map.near_size = [near_size.x.max(0) as usize, near_size.y.max(0) as usize];
        self.map.rect = [rect.x, rect.y, rect.z, rect.w];
    }

    /// Shares of meadow, earth, gravel and sand at (x, height, z); w = 1 − normal.y.
    #[func]
    fn shares(&self, at: Vector4) -> Vector4 {
        let [a, b, c, d] = self.map.shares(&spot(at, false)).ground;
        Vector4::new(a, b, c, d)
    }

    /// Chance 0..1 of grass for every point (as in `shares`); `lawn` = 1 where a lawn was
    /// planned: there only steepness counts.
    #[func]
    fn grass(&self, points: PackedVector4Array, lawn: PackedByteArray) -> PackedFloat32Array {
        let lawn = lawn.as_slice();
        points
            .as_slice()
            .iter()
            .enumerate()
            .map(|(i, p)| self.map.grass(&spot(*p, lawn.get(i) == Some(&1))))
            .collect()
    }
}

fn spot(p: Vector4, lawn: bool) -> Spot {
    Spot {
        x: p.x,
        y: p.y,
        z: p.z,
        steep: p.w,
        lawn,
    }
}
