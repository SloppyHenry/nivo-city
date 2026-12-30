//! How a boat moves: a slow start against the bow wave, then planing with less drag; it slides
//! sideways in turns, glides on without throttle and drifts with the flow. All speeds of the
//! hull are measured against the water, so the flow carries everything.

use super::{V2, bow};

/// Highest speed through the water the server expects (m/s).
pub const MAX_SPEED: f32 = 18.0;
/// Push of the screw at full throttle ahead and astern (m/s²), and how fast it builds up (1/s).
const THRUST: f32 = 4.6;
const REVERSE: f32 = 1.9;
const SPOOL: f32 = 1.6;
/// Extra push while the brake key works against the way.
const BRAKE: f32 = 2.6;
/// Drag: constant, per m/s, per (m/s)²; more of it astern.
const DRAG: [f32; 3] = [0.04, 0.10, 0.0095];
const DRAG_BACK: [f32; 3] = [0.04, 0.22, 0.05];
/// The bow wave: extra drag around this speed, gone once the boat planes.
const HUMP: f32 = 2.1;
const HUMP_AT: f32 = 5.0;
const HUMP_WIDTH: f32 = 2.4;
/// Speeds (m/s) between which the boat rises onto the water.
const PLANE: V2 = [5.0, 10.0];
/// Sideways way lost per second, slow and planing: low numbers slide.
const GRIP: V2 = [1.5, 2.3];
/// Turn rate (rad/s) from the water at the rudder and from the screw alone, how quickly it
/// comes, and the share left at top speed.
const TURN: f32 = 0.75;
const TURN_SCREW: f32 = 0.3;
const TURN_RATE: f32 = 1.9;
const TURN_FAST: f32 = 0.72;

/// State of one boat.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Boat {
    pub at: V2,
    pub yaw: f32,
    /// Velocity over the ground (xz, m/s).
    pub vel: V2,
    /// Turn rate (rad/s), positive = left.
    pub spin: f32,
    /// Power of the screw, -1..1.
    pub power: f32,
}

fn smooth(a: f32, b: f32, v: f32) -> f32 {
    let t = ((v - a) / (b - a)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// How far the boat planes at `speed` ahead: 0 = lies in the water, 1 = glides on it.
pub fn planing(speed: f32) -> f32 {
    smooth(PLANE[0], PLANE[1], speed)
}

fn hump(speed: f32) -> f32 {
    let d = (speed - HUMP_AT) / HUMP_WIDTH;
    (-d * d).exp()
}

fn drag(ahead: f32) -> f32 {
    let u = ahead.abs();
    let k = if ahead >= 0.0 { DRAG } else { DRAG_BACK };
    let wave = if ahead > 0.0 { HUMP * hump(u) } else { 0.0 };
    // Fades out at standstill, so nothing jitters around zero.
    (k[0] * (u * 4.0).min(1.0)) + k[1] * u + k[2] * u * u + wave * (u / 2.0).min(1.0)
}

impl Boat {
    /// Speed ahead and sideways (to +x of the hull) through water flowing with `flow`.
    pub fn way(&self, flow: V2) -> V2 {
        let f = bow(self.yaw);
        let d = [self.vel[0] - flow[0], self.vel[1] - flow[1]];
        [d[0] * f[0] + d[1] * f[1], d[0] * f[1] - d[1] * f[0]]
    }

    /// Velocities and turn rate after `dt` s; the way itself is up to [`super::hull`].
    /// `gas` -1..1, `steer` -1..1 (positive = right).
    pub fn drive(&mut self, dt: f32, gas: f32, steer: f32, brake: bool, flow: V2) {
        let [mut ahead, mut side] = self.way(flow);
        let gas = if brake { 0.0 } else { gas.clamp(-1.0, 1.0) };
        self.power += (gas - self.power) * (1.0 - (-SPOOL * dt).exp());
        let push = self.power * if self.power >= 0.0 { THRUST } else { REVERSE };
        ahead += push * dt;
        let mut lose = drag(ahead) * dt;
        if brake {
            lose += BRAKE * dt;
        }
        ahead -= ahead.signum() * lose.min(ahead.abs());
        let plane = planing(ahead);
        side *= (-(GRIP[0] + (GRIP[1] - GRIP[0]) * plane) * dt).exp();

        let water = (ahead / 5.0).clamp(-1.0, 1.0);
        let fast = 1.0 + (TURN_FAST - 1.0) * (ahead / MAX_SPEED).clamp(0.0, 1.0);
        let turn = water * TURN * fast + self.power * TURN_SCREW * (1.0 - water.abs());
        let want = -steer.clamp(-1.0, 1.0) * turn;
        self.spin += (want - self.spin) * (1.0 - (-TURN_RATE * dt).exp());

        // The hull turns away under its way: the old direction stays, it slides.
        let f = bow(self.yaw);
        self.vel = [
            flow[0] + f[0] * ahead + f[1] * side,
            flow[1] + f[1] * ahead - f[0] * side,
        ];
    }
}

/// How the hull lies in the picture: rise (m), bow up (rad), lean (rad, positive = to the
/// left) at `ahead` m/s turning with `spin` rad/s and pushed by `power`.
pub fn attitude(ahead: f32, spin: f32, power: f32) -> [f32; 3] {
    let plane = planing(ahead);
    let wave = if ahead > 0.0 { hump(ahead) } else { 0.0 };
    let bow_up = 0.13 * wave + 0.095 * plane + 0.02 * power;
    let lean = (spin * ahead * 0.028).clamp(-0.3, 0.3);
    [0.16 * plane, bow_up, lean]
}

/// Light rocking on the water at time `t`: heave (m), pitch and roll (rad); only for the
/// picture. Less of it at speed.
pub fn rock(t: f32, seed: f32, ahead: f32) -> [f32; 3] {
    let k = 1.0 / (1.0 + ahead.abs() * 0.25);
    [
        (t * 1.1 + seed).sin() * 0.025 * k,
        (t * 0.9 + seed * 1.7).sin() * 0.012 * k,
        (t * 0.63 + seed * 2.3).sin() * 0.022 * k,
    ]
}
