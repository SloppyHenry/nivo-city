//! `CarSoundNative`: the car sound ([`Synth`]) for an `AudioStreamGenerator` in GDScript.

use godot::prelude::*;

use super::spec::{Motor, Spec};
use super::synth::{Drive, Synth};

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct CarSoundNative {
    synth: Option<Synth>,
    buf: Vec<f32>,
}

#[godot_api]
impl CarSoundNative {
    /// Sound of vehicle type `typ` (motor and cylinders from the driving data) at `rate` Hz.
    #[func]
    fn configure(&mut self, typ: GString, rate: f32) {
        let s = Spec::of(&typ.to_string());
        self.synth = Some(Synth::new(s.motor, s.cylinders, rate));
    }

    /// true for an electric motor.
    #[func]
    fn electric(&self) -> bool {
        self.synth
            .as_ref()
            .is_some_and(|s| s.motor == Motor::Electric)
    }

    /// What the car does now: speed and top speed (m/s), throttle 0..1, braking, sideways
    /// skid (m/s), wheel spin 0..1, in the air.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn drive(
        &mut self,
        speed: f32,
        top: f32,
        throttle: f32,
        braking: bool,
        skid: f32,
        wheelspin: f32,
        airborne: bool,
    ) {
        if let Some(s) = self.synth.as_mut() {
            s.set(Drive {
                speed: speed.abs(),
                top,
                throttle: throttle.clamp(0.0, 1.0),
                braking,
                skid,
                wheelspin,
                airborne,
            });
        }
    }

    /// The next `frames` stereo frames.
    #[func]
    fn fill(&mut self, frames: i64) -> PackedVector2Array {
        let n = frames.clamp(0, 1 << 16) as usize;
        let Some(s) = self.synth.as_mut() else {
            return PackedVector2Array::new();
        };
        self.buf.resize(n, 0.0);
        s.fill(&mut self.buf);
        let out: Vec<Vector2> = self.buf.iter().map(|v| Vector2::new(*v, *v)).collect();
        PackedVector2Array::from(out.as_slice())
    }
}
