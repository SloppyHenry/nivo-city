//! Things lost in the water: an umbrella or a hat comes up and drifts with the current, a phone
//! goes down to the bed and stays there. Which one floats depends on the kind alone, and every
//! machine computes the same way from the same splash.

use godot::prelude::*;

use super::query::native::WaterQueryNative;

const G: f32 = 9.81;
/// Drift at the surface: share of the current.
const DRIFT: f32 = 0.8;
/// How quickly the speed along the water becomes that of the current (1/s).
const SLOW: f32 = 1.4;

/// One kind: lift over its weight under water (negative: sinks), drag per second up and down,
/// how deep (m) it lies at the surface, tumbling (rad/s) and how it lies in the end (rad).
#[derive(Clone, Copy)]
struct Kind {
    lift: f32,
    drag: f32,
    draught: f32,
    spin: f32,
    lies: f32,
}

/// Umbrella, hat, phone.
const KINDS: [Kind; 3] = [
    Kind {
        lift: 5.0,
        drag: 3.0,
        draught: 0.08,
        spin: 1.6,
        lies: 2.6,
    },
    Kind {
        lift: 4.0,
        drag: 4.0,
        draught: 0.05,
        spin: 2.2,
        lies: 0.15,
    },
    Kind {
        lift: -3.0,
        drag: 4.5,
        draught: 0.0,
        spin: 3.0,
        lies: 1.57,
    },
];

#[derive(Clone, Copy, Debug)]
struct Thing {
    at: [f32; 3],
    vel: [f32; 3],
    tilt: f32,
    yaw: f32,
}

/// One step in water of `level` over `bed` with the current `flow`.
fn step(t: &mut Thing, k: &Kind, level: f32, bed: f32, flow: (f32, f32), dt: f32) {
    let wet = level.is_finite() && t.at[1] < level;
    if wet {
        let rest = level - k.draught;
        if k.lift > 0.0 {
            // Up, and held at the surface.
            let up = ((rest - t.at[1]) * 12.0).clamp(-6.0, k.lift);
            t.vel[1] = (t.vel[1] + up * dt) * (-k.drag * dt).exp();
        } else {
            t.vel[1] = (t.vel[1] + k.lift * dt) * (-k.drag * 0.5 * dt).exp();
        }
        let on_bed = t.at[1] <= bed + 0.03;
        let share = if k.lift > 0.0 { DRIFT } else { DRIFT * 0.4 };
        let to = if on_bed {
            [0.0; 2]
        } else {
            [flow.0 * share, flow.1 * share]
        };
        let rate = if on_bed { 8.0 } else { SLOW };
        let keep = (-rate * dt).exp();
        t.vel[0] = to[0] + (t.vel[0] - to[0]) * keep;
        t.vel[2] = to[1] + (t.vel[2] - to[1]) * keep;
        t.tilt += (k.lies - t.tilt) * (1.0 - (-1.5 * dt).exp());
        t.yaw += k.spin * 0.12 * dt * if on_bed { 0.0 } else { 1.0 };
    } else {
        t.vel[1] -= G * dt;
        t.tilt += k.spin * dt;
        t.yaw += k.spin * 0.5 * dt;
    }
    for i in 0..3 {
        t.at[i] += t.vel[i] * dt;
    }
    if level.is_finite() {
        t.at[1] = t.at[1].max(bed + 0.02);
    }
}

/// One lost thing for GDScript (`Flotsam`).
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct FlotsamNative {
    thing: Option<(Thing, usize)>,
}

#[godot_api]
impl FlotsamNative {
    /// Kind (0 umbrella, 1 hat, 2 phone) leaving the hand at `at` with the speed `vel`.
    #[func]
    fn start(&mut self, kind: i64, at: Vector3, vel: Vector3, yaw: f32) {
        let thing = Thing {
            at: at.to_array(),
            vel: vel.to_array(),
            tilt: 0.0,
            yaw,
        };
        self.thing = Some((thing, (kind.max(0) as usize).min(KINDS.len() - 1)));
    }

    /// One step; a bank holds it. Returns the place.
    #[func]
    fn step(&mut self, water: Gd<WaterQueryNative>, dt: f32) -> Vector3 {
        let Some((t, kind)) = &mut self.thing else {
            return Vector3::ZERO;
        };
        let w = water.bind();
        let s = w.scene().sample(t.at[0], t.at[2]);
        let before = t.at;
        step(t, &KINDS[*kind], s.level, s.bed, s.flow, dt.min(0.05));
        if s.wet() && !w.scene().sample(t.at[0], t.at[2]).wet() {
            (t.at[0], t.at[2]) = (before[0], before[2]);
            (t.vel[0], t.vel[2]) = (0.0, 0.0);
        }
        Vector3::from_array(t.at)
    }

    /// Tilt and heading (rad).
    #[func]
    fn turn(&self) -> Vector2 {
        (self.thing.as_ref()).map_or(Vector2::ZERO, |(t, _)| Vector2::new(t.tilt, t.yaw))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn run(kind: usize, secs: f32) -> Thing {
        let mut t = Thing {
            at: [0.0, 3.0, 0.0],
            vel: [1.0, 0.0, 0.0],
            tilt: 0.0,
            yaw: 0.0,
        };
        for _ in 0..(secs * 60.0) as usize {
            step(&mut t, &KINDS[kind], 0.0, -4.0, (0.0, 1.0), 1.0 / 60.0);
            assert!(t.at[1] >= -4.0 && t.at.iter().all(|v| v.is_finite()));
        }
        t
    }

    #[test]
    fn umbrella_and_hat_float_away_and_the_phone_sinks() {
        for kind in [0, 1] {
            let t = run(kind, 20.0);
            assert!(t.at[1].abs() < 0.2, "{kind} floats: {t:?}");
            assert!(t.at[2] > 8.0, "{kind} drifts: {t:?}");
        }
        let t = run(2, 20.0);
        assert!(t.at[1] < -3.9, "{t:?}");
        assert!(t.at[2] < 6.0, "stays where it lies: {t:?}");
        assert_eq!(run(2, 30.0).at[2], run(2, 40.0).at[2]);
    }
}
