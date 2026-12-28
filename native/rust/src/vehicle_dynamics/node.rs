//! `CarDynamicsNative`: the player's car physics ([`Body`]) for GDScript (`CarPhysics`).

use godot::prelude::*;

use super::body::{Body, Controls};
use super::spec::Spec;

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct CarDynamicsNative {
    body: Option<Body>,
}

impl CarDynamicsNative {
    fn b(&mut self) -> &mut Body {
        self.body.get_or_insert_with(|| Body::new(Spec::default()))
    }
}

#[godot_api]
impl CarDynamicsNative {
    /// Vehicle type and the model's length, width, wheelbase and track (m). Keeps the pose.
    #[func]
    fn configure(&mut self, typ: GString, size: PackedFloat32Array) {
        let v = size.as_slice();
        let mut spec = Spec::of(&typ.to_string());
        if v.len() >= 4 {
            spec = spec.sized(v[0] as f64, v[1] as f64, v[2] as f64, v[3] as f64);
        }
        let old = self.body.take();
        let mut b = Body::new(spec);
        if let Some(o) = old {
            (b.pos, b.yaw, b.accel_factor, b.brake_factor, b.steer_factor) =
                (o.pos, o.yaw, o.accel_factor, o.brake_factor, o.steer_factor);
        }
        self.body = Some(b);
    }

    /// Type data as a dictionary (mass, power_kw, brake, grip, cg, top, motor, cylinders,
    /// drive, eye) for display, sound and camera.
    #[func]
    fn spec_of(typ: GString) -> VarDictionary {
        let s = Spec::of(&typ.to_string());
        let mut d = VarDictionary::new();
        d.set("mass", s.mass);
        d.set("power_kw", s.power / 1000.0 / super::spec::POWER_GAIN);
        d.set("brake", s.brake);
        d.set("grip", s.grip);
        d.set("cg", s.cg);
        d.set("top", s.top);
        d.set("motor", format!("{:?}", s.motor).to_lowercase());
        d.set("drive", format!("{:?}", s.drive).to_lowercase());
        d.set("cylinders", s.cylinders as i64);
        d.set(
            "eye",
            Vector3::new(s.eye[0] as f32, s.eye[1] as f32, s.eye[2] as f32),
        );
        d.set("known", Spec::known(&typ.to_string()));
        d
    }

    #[func]
    fn place(&mut self, at: Vector2, yaw: f64) {
        self.b().place([at.x as f64, at.y as f64], yaw);
    }

    /// Takes position, yaw and speed after GDScript moved the car (walls, limits).
    #[func]
    fn sync(&mut self, at: Vector2, yaw: f64, speed: f64) {
        self.b().sync([at.x as f64, at.y as f64], yaw, speed);
    }

    /// Top speed (m/s) and tuning factors (acceleration, brakes, steering).
    #[func]
    fn set_limits(&mut self, limit: f64, accel: f64, brake: f64, steer: f64) {
        let b = self.b();
        b.limit = limit.min(b.spec.top);
        (b.accel_factor, b.brake_factor, b.steer_factor) = (accel, brake, steer);
    }

    /// Road wetness (0 = dry, 1 = heavy rain) for reduced grip and traction control.
    #[func]
    fn set_wet(&mut self, wet: f64) {
        self.b().wet = wet.clamp(0.0, 1.0);
    }

    /// Road snow cover (0 = clear, 1 = snowed in) for lower grip and stability control.
    #[func]
    fn set_snow(&mut self, snow: f64) {
        self.b().snow = snow.clamp(0.0, 1.0);
    }

    /// One frame. `ground`: road heights under the wheels (front +x, front -x, rear +x,
    /// rear -x), NAN where there is none.
    #[func]
    fn step(
        &mut self,
        delta: f64,
        throttle: f64,
        steer: f64,
        brake: bool,
        ground: PackedFloat32Array,
    ) {
        let g = ground.as_slice();
        let h = |i: usize| g.get(i).map_or(f64::NAN, |v| *v as f64);
        let c = Controls {
            throttle,
            steer,
            brake,
        };
        self.b().step(delta, c, [h(0), h(1), h(2), h(3)]);
    }

    /// A crash: velocity change (xz), turn rate change (yaw sign) and the side push.
    #[func]
    fn knock(&mut self, dv: Vector2, spin: f64) {
        self.b().knock([dv.x as f64, dv.y as f64], spin);
    }

    /// Ran into a fixed thing: `n` points out of it, `at` is where it touched (xz). Returns
    /// the speed into it (m/s).
    #[func]
    fn bump(&mut self, n: Vector2, at: Vector2) -> f64 {
        self.b()
            .bump([n.x as f64, n.y as f64], [at.x as f64, at.y as f64])
    }

    /// Position (xz), yaw, speed forward, front wheel angle.
    #[func]
    fn state(&mut self) -> PackedFloat64Array {
        let b = self.b();
        PackedFloat64Array::from(vec![b.pos[0], b.pos[1], b.yaw, b.u, b.steer])
    }

    /// Body pose: height of the origin, `rotation.x`, `rotation.z` (springs, ground,
    /// flight and tipping together).
    #[func]
    fn pose(&mut self) -> Vector3 {
        let b = self.b();
        let (gp, gr) = b.lift.angles();
        let y = b.lift.y + b.lift.tip_lift(&b.spec);
        Vector3::new(
            y as f32,
            (gp + b.chassis.pitch) as f32,
            (gr + b.chassis.roll) as f32,
        )
    }

    /// Lean of the body on its springs alone (`rotation.x`, `rotation.z`): the wheels stay
    /// on the ground and do not take part in it.
    #[func]
    fn springs(&mut self) -> Vector2 {
        let c = &self.b().chassis;
        Vector2::new(c.pitch as f32, c.roll as f32)
    }

    /// For sound and effects: speed sideways (skid), wheel spin 0..1, braking, in the air,
    /// rolled over, landing speed of the last touchdown (negative, m/s), forward accel.
    #[func]
    fn feel(&mut self) -> PackedFloat32Array {
        let b = self.b();
        let landed = std::mem::take(&mut b.lift.landed);
        PackedFloat32Array::from(vec![
            b.skid as f32,
            b.wheelspin as f32,
            f32::from(u8::from(b.braking)),
            f32::from(u8::from(!b.lift.contact())),
            f32::from(u8::from(b.lift.upset())),
            landed as f32,
            b.ax as f32,
        ])
    }

    /// Mass (kg) and half width and half length (m), for crashes.
    #[func]
    fn hitter(&mut self) -> Vector3 {
        let b = self.b();
        Vector3::new(
            b.spec.mass as f32,
            b.spec.half_width as f32,
            b.spec.half_len as f32,
        )
    }
}
