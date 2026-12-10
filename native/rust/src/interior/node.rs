//! Godot interface of the interior logic.

use godot::prelude::*;

use super::furnish::furnish;
use super::grid::Grid;
use super::layout::Plan;

fn rect4(rect: Rect2) -> [f64; 4] {
    let (p, s) = (rect.position, rect.size);
    [
        f64::from(p.x),
        f64::from(p.y),
        f64::from(p.x + s.x),
        f64::from(p.y + s.y),
    ]
}

fn v3(v: [f64; 3]) -> Vector3 {
    Vector3::new(v[0] as f32, v[1] as f32, v[2] as f32)
}

/// Static interface (`ClassDB.class_call_static`). `rect` is the outline in xz.
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct InteriorPlanNative;

#[godot_api]
impl InteriorPlanNative {
    /// {blocks: PackedVector3Array (min, max per box), roles: PackedInt32Array,
    /// lights: PackedVector3Array, door_x, has_lift, lift: Vector3}.
    #[func]
    fn floor(rect: Rect2, door_x: f64, floors: i64, height: f64, index: i64) -> VarDictionary {
        let plan = Plan {
            rect: rect4(rect),
            door_x,
            floors: floors.max(1),
            height,
        };
        let floor = plan.floor(index);
        let mut blocks = PackedVector3Array::new();
        let mut roles = PackedInt32Array::new();
        for b in &floor.blocks {
            blocks.push(v3(b.min));
            blocks.push(v3(b.max));
            roles.push(b.role as i32);
        }
        let lights: PackedVector3Array = floor.lights.iter().map(|&l| v3(l)).collect();
        let lift = plan.lift();
        let at = lift.unwrap_or_default();
        vdict! {
            "blocks" => &blocks,
            "roles" => &roles,
            "lights" => &lights,
            "door_x" => plan.door(),
            "has_lift" => lift.is_some(),
            "lift" => v3([at[0], 0.0, at[1]]),
        }
    }

    /// Array of {part, pos: Vector2 (xz), turns, size: Vector2, height}.
    #[func]
    fn furnish(rect: Rect2, door_x: f64, pub_room: bool) -> VarArray {
        furnish(rect4(rect), door_x, pub_room)
            .iter()
            .map(|p| {
                vdict! {
                    "part" => &GString::from(p.part),
                    "pos" => Vector2::new(p.x as f32, p.z as f32),
                    "turns" => p.turns,
                    "size" => Vector2::new(p.size[0] as f32, p.size[1] as f32),
                    "height" => p.height,
                }
                .to_variant()
            })
            .collect()
    }
}

/// Grid over door positions; ids are the order of insertion.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct InteriorGridNative {
    grid: Grid,
}

#[godot_api]
impl InteriorGridNative {
    #[func]
    fn insert(&mut self, id: i32, x: f64, z: f64) {
        self.grid.insert(id, x, z);
    }

    /// Ids within `radius`, nearest first.
    #[func]
    fn near(&self, x: f64, z: f64, radius: f64) -> PackedInt32Array {
        PackedInt32Array::from(self.grid.near(x, z, radius).as_slice())
    }
}
