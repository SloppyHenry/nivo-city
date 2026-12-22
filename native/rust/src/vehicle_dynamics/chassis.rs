//! The body on its springs: it dives when braking, squats when pulling away and leans
//! out of a curve. A damped spring per axis, driven by the car's accelerations; the
//! same for the player's car and the AI cars.
//!
//! Angles follow Godot's `rotation`: `pitch` = `rotation.x` (positive = nose down),
//! `roll` = `rotation.z` (positive = the car's +x side, its left, up).

use super::spec::{G, Spec};

/// Damping ratio of the body springs (a little bounce, then still).
const DAMPING: f64 = 0.45;
/// Body lean per g of an average car at 1.5 Hz (rad).
const PITCH_PER_G: f64 = 0.045;
const ROLL_PER_G: f64 = 0.075;
/// Largest lean on the springs before the bump stops (rad).
const MAX_PITCH: f64 = 0.09;
const MAX_ROLL: f64 = 0.12;

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Chassis {
    pub pitch: f64,
    pub pitch_rate: f64,
    pub roll: f64,
    pub roll_rate: f64,
}

/// Lean per g of `spec` on its springs (rad): soft, tall cars lean more.
pub fn lean_per_g(spec: &Spec) -> (f64, f64) {
    let soft = (1.5 / spec.susp_hz).powi(2);
    let tall = spec.cg / 0.55;
    (
        PITCH_PER_G * soft * tall * (2.7 / spec.wheelbase).sqrt(),
        ROLL_PER_G * soft * tall * (1.6 / spec.track),
    )
}

impl Chassis {
    /// One step: `ax` forward and `ay` rightward acceleration of the car (m/s²).
    pub fn step(&mut self, spec: &Spec, ax: f64, ay: f64, dt: f64) {
        let (kp, kr) = lean_per_g(spec);
        let w = std::f64::consts::TAU * spec.susp_hz;
        // Braking (ax < 0) dives the nose; a right curve (ay > 0) leans onto the +x side.
        let pitch_to = (-ax / G * kp).clamp(-MAX_PITCH, MAX_PITCH);
        let roll_to = (-ay / G * kr).clamp(-MAX_ROLL, MAX_ROLL);
        let n = ((dt * w * 4.0).ceil() as usize).clamp(1, 16);
        let h = dt / n as f64;
        for _ in 0..n {
            self.pitch_rate +=
                (w * w * (pitch_to - self.pitch) - 2.0 * DAMPING * w * self.pitch_rate) * h;
            self.roll_rate +=
                (w * w * (roll_to - self.roll) - 2.0 * DAMPING * w * self.roll_rate) * h;
            self.pitch += self.pitch_rate * h;
            self.roll += self.roll_rate * h;
        }
        self.pitch = self.pitch.clamp(-MAX_PITCH * 1.5, MAX_PITCH * 1.5);
        self.roll = self.roll.clamp(-MAX_ROLL * 1.5, MAX_ROLL * 1.5);
    }

    /// A knock: the body swings with these angular speeds (rad/s) on top.
    pub fn kick(&mut self, pitch_rate: f64, roll_rate: f64) {
        self.pitch_rate += pitch_rate;
        self.roll_rate += roll_rate;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn settle(spec: &Spec, ax: f64, ay: f64) -> Chassis {
        let mut c = Chassis::default();
        for _ in 0..240 {
            c.step(spec, ax, ay, 1.0 / 60.0);
        }
        c
    }

    #[test]
    fn braking_dives_and_pulling_away_squats() {
        let s = Spec::of("car_hatchback");
        assert!(settle(&s, -8.0, 0.0).pitch > 0.02);
        assert!(settle(&s, 4.0, 0.0).pitch < -0.01);
    }

    #[test]
    fn a_right_curve_leans_onto_the_left_side() {
        let s = Spec::of("car_hatchback");
        let c = settle(&s, 0.0, 6.0);
        assert!(c.roll < -0.02, "{}", c.roll);
    }

    #[test]
    fn a_van_leans_more_than_a_roadster() {
        let (van, roadster) = (Spec::of("util_delivery_van"), Spec::of("car_roadster"));
        let a = settle(&van, 0.0, 5.0).roll.abs();
        let b = settle(&roadster, 0.0, 5.0).roll.abs();
        assert!(a > b * 1.5, "{a} {b}");
    }

    #[test]
    fn it_swings_back_and_settles() {
        let s = Spec::of("car_hatchback");
        let mut c = settle(&s, -8.0, 0.0);
        let dive = c.pitch;
        let mut overshoot: f64 = 0.0;
        for _ in 0..240 {
            c.step(&s, 0.0, 0.0, 1.0 / 60.0);
            overshoot = overshoot.min(c.pitch);
        }
        assert!(overshoot < -dive * 0.05, "rocks back: {overshoot}");
        assert!(c.pitch.abs() < 1e-3);
    }
}
