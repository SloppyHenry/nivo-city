//! Steps in front of the house doors: read from the model's own triangles (stored in the
//! building meta) and asked for the walking height of the figures.

pub mod rects;
pub mod world;

use godot::prelude::*;
use world::Steps;

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct DoorStepsNative {
    steps: Steps,
}

#[godot_api]
impl DoorStepsNative {
    /// Flat list `x0, z0, x1, z1, y` per step in front of the door at `pos` facing `dir`,
    /// read from the model's triangles (`faces`, three corners each, model space).
    #[func]
    fn rects(
        faces: PackedVector3Array,
        pos: Vector3,
        dir: Vector2,
        width: f32,
    ) -> PackedFloat32Array {
        let faces: Vec<[f32; 3]> = faces.as_slice().iter().map(|v| [v.x, v.y, v.z]).collect();
        let found = rects::step_rects(&faces, [pos.x, pos.z], [dir.x, dir.y], width);
        PackedFloat32Array::from(found.concat().as_slice())
    }

    #[func]
    fn clear(&mut self) {
        self.steps = Steps::default();
    }

    /// Adds the steps (as from `rects`) of a house placed at `xf` (turned around y only).
    #[func]
    fn add(&mut self, xf: Transform3D, rects: PackedFloat32Array) {
        let x = xf.basis.col_a();
        let z = xf.basis.col_c();
        let o = xf.origin;
        for r in rects.as_slice().as_chunks::<5>().0 {
            let place = world::Place {
                origin: [o.x, o.y, o.z],
                x_axis: [x.x, x.z],
                z_axis: [z.x, z.z],
            };
            self.steps.add(&place, [r[0], r[1], r[2], r[3], r[4]]);
        }
    }

    /// Highest step at (x, z) that feet at `near` can step onto (`near` may be infinite);
    /// NaN without one.
    #[func]
    fn height_at(&self, x: f64, z: f64, near: f64) -> f64 {
        self.steps
            .height_at(x as f32, z as f32, near as f32)
            .map_or(f64::NAN, f64::from)
    }
}
