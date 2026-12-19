//! `TerrainToolsNative`: height brushes of the map editor (smooth, slope, plateau,
//! noise, erosion). Pure kernels in the submodules, this file only converts the Godot types.
//! Every function takes the height grid and returns the changed copy.

pub(crate) mod erosion;
pub(crate) mod grid;
pub(crate) mod kernels;
#[cfg(test)]
mod tests;

use godot::prelude::*;
use grid::Field;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct TerrainToolsNative;

fn field(grid: Vector2i, origin: Vector2, cell: f32, limits: Vector2) -> Field {
    Field {
        cols: grid.x,
        rows: grid.y,
        ox: origin.x,
        oz: origin.y,
        cell,
        lo: limits.x,
        hi: limits.y,
    }
}

fn pt(v: Vector2) -> (f32, f32) {
    (v.x, v.y)
}

#[godot_api]
impl TerrainToolsNative {
    /// Smooths in the circle; the averaging window grows with the radius.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn smooth(
        heights: PackedFloat32Array,
        grid: Vector2i,
        origin: Vector2,
        cell: f32,
        limits: Vector2,
        locked: PackedByteArray,
        pos: Vector2,
        radius: f32,
        strength: f32,
    ) -> PackedFloat32Array {
        let f = field(grid, origin, cell, limits);
        let mut h = heights.to_vec();
        kernels::smooth(&mut h, &f, locked.as_slice(), pt(pos), radius, strength);
        PackedFloat32Array::from(h.as_slice())
    }

    /// Slope from `a` to `b` on top of `base` (heights at the stroke start); the end
    /// heights are read from `base`. `half` is the half width of the band.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn slope(
        base: PackedFloat32Array,
        grid: Vector2i,
        origin: Vector2,
        cell: f32,
        limits: Vector2,
        locked: PackedByteArray,
        a: Vector2,
        b: Vector2,
        half: f32,
        strength: f32,
    ) -> PackedFloat32Array {
        let f = field(grid, origin, cell, limits);
        let mut h = base.to_vec();
        if f.fits(h.len()) {
            let ha = f.height_at(&h, a.x, a.y);
            let hb = f.height_at(&h, b.x, b.y);
            kernels::slope(
                &mut h,
                &f,
                locked.as_slice(),
                pt(a),
                pt(b),
                ha,
                hb,
                half,
                strength,
            );
        }
        PackedFloat32Array::from(h.as_slice())
    }

    /// Lifts up to `target` (never lowers), soft edge relative to `base`.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn plateau(
        heights: PackedFloat32Array,
        base: PackedFloat32Array,
        grid: Vector2i,
        origin: Vector2,
        cell: f32,
        limits: Vector2,
        locked: PackedByteArray,
        pos: Vector2,
        radius: f32,
        target: f32,
        rate: f32,
    ) -> PackedFloat32Array {
        let f = field(grid, origin, cell, limits);
        let mut h = heights.to_vec();
        let b = base.to_vec();
        kernels::plateau(
            &mut h,
            &b,
            &f,
            locked.as_slice(),
            pt(pos),
            radius,
            target,
            rate,
        );
        PackedFloat32Array::from(h.as_slice())
    }

    /// Noise of amplitude `amp` m around `base`, fixed `seed` per stroke.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn noise(
        heights: PackedFloat32Array,
        base: PackedFloat32Array,
        grid: Vector2i,
        origin: Vector2,
        cell: f32,
        limits: Vector2,
        locked: PackedByteArray,
        pos: Vector2,
        radius: f32,
        amp: f32,
        seed: i64,
        rate: f32,
    ) -> PackedFloat32Array {
        let f = field(grid, origin, cell, limits);
        let mut h = heights.to_vec();
        let b = base.to_vec();
        let s = seed as u32;
        kernels::noise(
            &mut h,
            &b,
            &f,
            locked.as_slice(),
            pt(pos),
            radius,
            amp,
            s,
            rate,
        );
        PackedFloat32Array::from(h.as_slice())
    }

    /// One erosion stamp (droplets + slumping); `seed` changes per stamp.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn erode(
        heights: PackedFloat32Array,
        base: PackedFloat32Array,
        grid: Vector2i,
        origin: Vector2,
        cell: f32,
        limits: Vector2,
        locked: PackedByteArray,
        pos: Vector2,
        radius: f32,
        strength: f32,
        seed: i64,
    ) -> PackedFloat32Array {
        let f = field(grid, origin, cell, limits);
        let mut h = heights.to_vec();
        erosion::erode(
            &mut h,
            base.as_slice(),
            &f,
            locked.as_slice(),
            pt(pos),
            radius,
            strength,
            seed as u32,
        );
        PackedFloat32Array::from(h.as_slice())
    }

    /// Half edge in cells of the smoothing window (for tests and the fallback).
    #[func]
    fn smooth_kernel(radius: f32, cell: f32) -> i32 {
        kernels::smooth_kernel(radius, cell)
    }

    /// Fractal noise in [-1, 1] at (x, z) (shared with the fallback for tests).
    #[func]
    fn fbm(x: f32, z: f32, seed: i64) -> f32 {
        kernels::fbm(x, z, seed as u32)
    }
}
