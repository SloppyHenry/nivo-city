//! `MapEdgeNative`: how the world ends at the map border (key `rand` of the map): the terrain
//! step for the border strip, the soft border for players and cars, and the street exits.

mod guard;
mod shape;
#[cfg(test)]
mod tests;

use crate::terrain_tools::grid::Field;
use godot::prelude::*;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct MapEdgeNative;

fn area(r: Rect2) -> guard::Area {
    guard::Area {
        x0: r.position.x,
        z0: r.position.y,
        x1: r.position.x + r.size.x,
        z1: r.position.y + r.size.y,
    }
}

#[godot_api]
impl MapEdgeNative {
    /// Copy of `heights` with the border strip of `width` m shaped as `kind` (`meer`, `berge`,
    /// `dunst`); unknown kinds return the heights unchanged. Cells with `locked == 1` stay.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn shape(
        heights: PackedFloat32Array,
        grid: Vector2i,
        origin: Vector2,
        cell: f32,
        limits: Vector2,
        locked: PackedByteArray,
        kind: GString,
        width: f32,
        seed: i64,
    ) -> PackedFloat32Array {
        let mut h = heights.to_vec();
        if let Some(k) = shape::Kind::from_name(&kind.to_string()) {
            let f = Field {
                cols: grid.x,
                rows: grid.y,
                ox: origin.x,
                oz: origin.y,
                cell,
                lo: limits.x,
                hi: limits.y,
            };
            shape::shape(&mut h, &f, locked.as_slice(), k, width, seed as u32);
        }
        PackedFloat32Array::from(h.as_slice())
    }

    /// Soft border: [vx, vz, x, z, warn] for position `pos` and velocity `vel` in `rect`.
    #[func]
    fn guard(rect: Rect2, pos: Vector2, vel: Vector2) -> PackedFloat32Array {
        let s = guard::step(&area(rect), (pos.x, pos.y), (vel.x, vel.y));
        PackedFloat32Array::from(&[s.vel.0, s.vel.1, s.pos.0, s.pos.1, s.warn][..])
    }

    /// Street ends [x, z, dx, dz]* that reach the border of `rect` within `reach` m, moved
    /// onto the border with a unit direction.
    #[func]
    fn exits(rect: Rect2, ends: PackedFloat32Array, reach: f32) -> PackedFloat32Array {
        PackedFloat32Array::from(guard::exits(&area(rect), ends.as_slice(), reach).as_slice())
    }
}
