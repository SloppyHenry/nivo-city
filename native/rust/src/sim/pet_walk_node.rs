//! Godot binding of the following pet (`pet_walk.rs`): one object per pet along.

use godot::prelude::*;

use super::pet_walk::{PetWalk, Quirk};

/// The pet of one player figure; [method step] moves it beside the owner.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct PetWalkNative {
    walk: Option<PetWalk>,
}

#[godot_api]
impl PetWalkNative {
    /// Kind data from `haustiere.json`: quirk name, pace, size, whether it is leashed.
    #[func]
    fn setup(&mut self, quirk: GString, tempo: f64, size: f64, leashed: bool, seed: i64) {
        let q = Quirk::of(&quirk.to_string());
        self.walk = Some(PetWalk::new(
            q,
            tempo as f32,
            size as f32,
            leashed,
            seed as u64,
        ));
    }

    /// One step: owner position (xz), heading (xz), speed (m/s), seconds.
    /// Returns [x, z, act, sound (1 = make the sound now)].
    #[func]
    fn step(
        &mut self,
        owner: Vector2,
        heading: Vector2,
        speed: f64,
        dt: f64,
    ) -> PackedFloat32Array {
        let Some(w) = self.walk.as_mut() else {
            return PackedFloat32Array::new();
        };
        let sound = w.step(
            [owner.x, owner.y],
            [heading.x, heading.y],
            speed as f32,
            dt as f32,
        );
        PackedFloat32Array::from(&[
            w.pos[0],
            w.pos[1],
            w.act as i32 as f32,
            f32::from(u8::from(sound)),
        ])
    }

    /// Leash length or free distance in metres.
    #[func]
    fn reach(&self) -> f64 {
        self.walk.as_ref().map_or(0.0, |w| w.reach() as f64)
    }
}
