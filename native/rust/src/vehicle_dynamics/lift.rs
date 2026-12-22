//! The car's height over the road and its tipping: springs press the body onto the
//! ground under the four wheels, but can only push, so over a crest or off a ramp the
//! car takes off, flies on its own momentum and lands with a bounce. A hard curve or a
//! side hit lifts the inner wheels; past the balance point the car falls on its side or
//! roof and is put back on its wheels after a while.
//!
//! Angles in Godot's `rotation` sense (see [`super::chassis`]).

use super::spec::{G, Spec};
use std::f64::consts::{FRAC_PI_2, PI, TAU};

/// Damping ratio of the heave spring; landing offsets spring back this fast (Hz).
const HEAVE_DAMPING: f64 = 0.5;
const SETTLE_HZ: f64 = 2.2;
/// Ground speed that still feeds the damper (m/s), so steps don't fire the car up.
const MAX_GROUND_SPEED: f64 = 3.0;
/// The body sinks at most this far into the ground before the bump stops (m).
const BUMP_STOP: f64 = 0.12;
/// Like `CarPose`: a wheel may float this high or sink this deep at steps (m).
const MAX_HOVER: f64 = 0.14;
const MAX_SINK: f64 = 0.045;
/// Nose drops in the air with this angular acceleration (rad/s²) once the car flies.
const NOSE_DROP: f64 = 0.6;
/// Rolled over: lying still this long (s), then back on the wheels.
const UPSET_REST: f64 = 3.0;
/// A side hit harder than this (m/s) kicks the tipping.
const TIP_KICK_FROM: f64 = 4.0;

#[derive(Clone, Copy, Debug, Default)]
pub struct Lift {
    /// Height of the car's origin (ground contact centre) and its vertical speed.
    pub y: f64,
    pub vy: f64,
    /// Road plane under the wheels: height and angles (`rotation.x`, `rotation.z`).
    pub ground: f64,
    pub ground_pitch: f64,
    pub ground_roll: f64,
    /// Extra angles from flying and landing, and their rates.
    pub pitch: f64,
    pub roll: f64,
    pitch_rate: f64,
    roll_rate: f64,
    /// Tipping about the outer wheels (`rotation.z` sense) and its rate.
    pub tip: f64,
    tip_rate: f64,
    pub air_time: f64,
    upset_time: f64,
    in_contact: bool,
    started: bool,
    /// Vertical speed at the last landing (m/s, negative), for sound and rumble.
    pub landed: f64,
}

/// Height and angles of the road plane under `h` (front +x, front -x, rear +x, rear -x).
pub fn plane(h: [f64; 4], wheelbase: f64, track: f64) -> Option<(f64, f64, f64)> {
    let known: Vec<f64> = h.iter().copied().filter(|v| v.is_finite()).collect();
    if known.is_empty() {
        return None;
    }
    let mean = known.iter().sum::<f64>() / known.len() as f64;
    let h = h.map(|v| if v.is_finite() { v } else { mean });
    let rise = (h[0] + h[1] - h[2] - h[3]) * 0.5;
    let lean = (h[0] + h[2] - h[1] - h[3]) * 0.5;
    let twist = (h[0] - h[1] - h[2] + h[3]).abs() * 0.25;
    let lift = (twist.min(MAX_HOVER - twist)).max(twist - MAX_SINK);
    Some((mean + lift, -rise.atan2(wheelbase), lean.atan2(track)))
}

impl Lift {
    /// On the wheels with the springs at rest (grounded, upright).
    pub fn contact(&self) -> bool {
        self.in_contact
    }

    /// On its side or roof.
    pub fn upset(&self) -> bool {
        self.tip.abs() > FRAC_PI_2 - 0.1
    }

    /// Share of tyre grip left: none in the air, less the more the car tips.
    pub fn grip(&self) -> f64 {
        if !self.in_contact {
            return 0.0;
        }
        (1.0 - self.tip.abs() / 0.6).clamp(0.0, 1.0)
    }

    /// The body's angles in total, without the springs of the [`super::chassis::Chassis`].
    pub fn angles(&self) -> (f64, f64) {
        (
            self.ground_pitch + self.pitch,
            self.ground_roll + self.roll + self.tip,
        )
    }

    /// How far the body must be raised so a tipped box of `spec` stays above the ground.
    pub fn tip_lift(&self, spec: &Spec) -> f64 {
        let (s, c) = self.tip.abs().sin_cos();
        let height = spec.cg * 2.6;
        (spec.half_width * s - (height * c).min(0.0)).max(0.0)
    }

    /// One frame: `h` road heights under the wheels, `ay` sideways acceleration to the right.
    pub fn step(&mut self, spec: &Spec, h: [f64; 4], ay: f64, speed: f64, dt: f64) {
        let Some((mid, gp, gr)) = plane(h, spec.wheelbase, spec.track) else {
            self.in_contact = true;
            return;
        };
        if !self.started {
            (self.y, self.ground, self.ground_pitch, self.ground_roll) = (mid, mid, gp, gr);
            (self.started, self.in_contact) = (true, true);
        }
        let ground_v = ((mid - self.ground) / dt).clamp(-MAX_GROUND_SPEED, MAX_GROUND_SPEED);
        self.ground = mid;
        let w = TAU * spec.susp_hz;
        let sag = G / (w * w);
        let was = self.in_contact;
        let push = G + w * w * (mid - self.y) + 2.0 * HEAVE_DAMPING * w * (ground_v - self.vy);
        self.in_contact = self.y <= mid + sag + 0.01;
        let up = if self.in_contact { push.max(0.0) } else { 0.0 };
        self.vy += (up - G) * dt;
        self.y += self.vy * dt;
        if self.y < mid - BUMP_STOP {
            self.y = mid - BUMP_STOP;
            self.vy = self.vy.max(ground_v);
        }
        if self.in_contact {
            if !was {
                self.landed = self.vy.min(0.0);
            }
            self.air_time = 0.0;
            let k = 1.0 - (-25.0 * dt).exp();
            self.ground_pitch += (gp - self.ground_pitch) * k;
            self.ground_roll += (gr - self.ground_roll) * k;
            self.settle(dt);
        } else {
            if was {
                // Leaving the road: keep turning as the road turned the car.
                self.pitch_rate += (gp - self.ground_pitch) / dt * 0.5;
                self.roll_rate += (gr - self.ground_roll) / dt * 0.5;
            }
            self.air_time += dt;
            self.pitch_rate += NOSE_DROP * dt;
            self.pitch += self.pitch_rate * dt;
            self.roll += self.roll_rate * dt;
        }
        self.tip_step(spec, ay, speed, dt);
    }

    /// On the ground the flight angles spring back to the road.
    fn settle(&mut self, dt: f64) {
        let w = TAU * SETTLE_HZ;
        for (a, r) in [
            (&mut self.pitch, &mut self.pitch_rate),
            (&mut self.roll, &mut self.roll_rate),
        ] {
            *r += (-w * w * *a - 2.0 * 0.6 * w * *r) * dt;
            *a += *r * dt;
        }
    }

    /// Wheels lift on one side when the push outward beats the weight's lever.
    fn tip_step(&mut self, spec: &Spec, ay: f64, speed: f64, dt: f64) {
        if self.upset() {
            self.tip_rate = 0.0;
            self.upset_time += dt;
            if self.upset_time > UPSET_REST && speed < 1.0 {
                self.right_up();
            }
            return;
        }
        // Push toward the +x side: curve to the right, or gravity down a slope to +x.
        let push = if self.in_contact {
            ay - G * self.ground_roll.sin()
        } else {
            0.0
        };
        let half = spec.track * 0.5;
        let base = half.atan2(spec.cg);
        let arm = half.hypot(spec.cg);
        let gyr = (spec.track * spec.track + 4.0 * spec.cg * spec.cg) / 12.0;
        let phi = self.tip.abs();
        let side = if self.tip != 0.0 {
            self.tip.signum()
        } else if self.tip_rate != 0.0 {
            self.tip_rate.signum()
        } else {
            -push.signum()
        };
        let toward = -side * push;
        let lean = base - phi;
        let acc = (toward * lean.cos() - G * lean.sin()) * arm / (arm * arm + gyr);
        if phi <= 0.0 && acc <= 0.0 && self.tip_rate.abs() < 1e-9 {
            return;
        }
        let mut rate = self.tip_rate * side + acc * dt;
        let mut phi = phi + rate * dt;
        if phi <= 0.0 {
            (phi, rate) = (0.0, 0.0);
        }
        if (FRAC_PI_2..PI).contains(&phi) && rate > 0.0 && rate < 3.0 {
            (phi, rate) = (FRAC_PI_2, 0.0);
        }
        if phi >= PI {
            (phi, rate) = (PI, 0.0);
        }
        self.tip = phi * side;
        self.tip_rate = rate * side;
    }

    /// A hit from the side with `toward_x` m/s pushing toward +x kicks the tipping.
    pub fn kick(&mut self, spec: &Spec, toward_x: f64) {
        let hard = toward_x.abs() - TIP_KICK_FROM;
        if hard <= 0.0 {
            return;
        }
        // Pushed toward +x at the body: the +x side dips, the car tips that way.
        let rate = hard * spec.cg / (spec.track * spec.track * 0.5);
        self.tip_rate -= toward_x.signum() * rate;
        self.vy += hard * 0.15;
    }

    /// Back on the wheels after lying on the side or roof.
    pub fn right_up(&mut self) {
        (self.tip, self.tip_rate, self.upset_time) = (0.0, 0.0, 0.0);
        (self.pitch, self.roll, self.pitch_rate, self.roll_rate) = (0.0, 0.0, 0.0, 0.0);
        self.y += 0.4;
    }
}
