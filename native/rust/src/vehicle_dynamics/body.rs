//! Driving physics of the player's car: a single-track model with tyre grip (the car can
//! slide), power and traction limits, brakes and drag from [`Spec`], weight that shifts
//! between the axles, the body on its springs ([`Chassis`]) and the car's height over
//! the ground ([`super::lift`]): it takes off over crests and can tip over.
//!
//! Conventions as in `CarPhysics` (GDScript): position in the xz plane, yaw 0 faces +z,
//! growing yaw turns left, forward = (sin yaw, cos yaw), steering positive = right.
//! Inside, `v` is the sideways speed to the right and `r` the turn rate to the right.

use super::chassis::Chassis;
use super::force::drive_shares;
use super::lift::Lift;
use super::spec::{G, Spec};

/// Steering: largest wheel angle (rad), how fast it turns (rad/s), loss at top speed.
pub const MAX_STEER: f64 = 0.55;
const STEER_SPEED: f64 = 3.0;
const STEER_LOSS: f64 = 0.6;
/// Fastest reverse (m/s) and the speed below which the car counts as standing.
pub const MAX_REVERSE: f64 = 7.0;
pub const STAND: f64 = 0.5;
/// Rolling resistance and engine braking while coasting (m/s²).
pub(super) const COAST: f64 = 1.4;
/// Slip angle at which a tyre grips best (rad).
const PEAK_SLIP: f64 = 0.13;
/// Below this speed the car follows its wheels exactly (m/s), above it the tyres slide.
const KINEMATIC: (f64, f64) = (1.5, 4.0);
/// Seconds a car slides freely after a crash.
const LOOSE_S: f64 = 1.2;
/// Running into fixed things: bounce share, fastest turn afterwards (rad/s), and the speed
/// (m/s) from which the tyres slide.
const BOUNCE: f64 = 0.12;
const MAX_BUMP_TURN: f64 = 2.5;
const HARD_BUMP: f64 = 2.5;
/// Sliding on the side or roof (m/s² deceleration).
const SCRAPE: f64 = 6.0;
/// Physics substeps per frame.
const SUBSTEPS: usize = 4;

#[derive(Clone, Copy, Debug, Default)]
pub struct Controls {
    /// -1..1: positive = gas, negative = brake, then reverse.
    pub throttle: f64,
    /// -1..1: positive = right.
    pub steer: f64,
    pub brake: bool,
}

#[derive(Clone, Debug)]
pub struct Body {
    pub spec: Spec,
    pub pos: [f64; 2],
    pub yaw: f64,
    /// Speed forward and to the right (m/s), turn rate to the right (rad/s).
    pub u: f64,
    pub v: f64,
    pub r: f64,
    /// Front wheel angle (rad, positive = right).
    pub steer: f64,
    /// Current top speed (battery, tuning) and tuning factors.
    pub limit: f64,
    pub accel_factor: f64,
    pub brake_factor: f64,
    pub steer_factor: f64,
    /// Accelerations of the last step (m/s², forward and to the right).
    pub ax: f64,
    pub ay: f64,
    /// Drive wheels spin (0 = grip, 1 = far beyond) and tyres slide sideways (m/s).
    pub wheelspin: f64,
    pub skid: f64,
    pub braking: bool,
    /// Road wetness (0 = dry, 1 = heavy rain) and snow cover (0 = clear, 1 = snowed in).
    pub wet: f64,
    pub snow: f64,
    /// 1 right after a crash, fades to 0: the tyres slide instead of following the wheels.
    loose: f64,
    pub chassis: Chassis,
    pub lift: Lift,
}

impl Body {
    pub fn new(spec: Spec) -> Self {
        Body {
            limit: spec.top,
            spec,
            pos: [0.0; 2],
            yaw: 0.0,
            u: 0.0,
            v: 0.0,
            r: 0.0,
            steer: 0.0,
            accel_factor: 1.0,
            brake_factor: 1.0,
            steer_factor: 1.0,
            ax: 0.0,
            ay: 0.0,
            wheelspin: 0.0,
            skid: 0.0,
            braking: false,
            wet: 0.0,
            snow: 0.0,
            loose: 0.0,
            chassis: Chassis::default(),
            lift: Lift::default(),
        }
    }

    pub fn forward(&self) -> [f64; 2] {
        [self.yaw.sin(), self.yaw.cos()]
    }

    /// To the right of the car (xz).
    pub fn right(&self) -> [f64; 2] {
        [-self.yaw.cos(), self.yaw.sin()]
    }

    /// World velocity (xz, m/s).
    pub fn velocity(&self) -> [f64; 2] {
        let (f, s) = (self.forward(), self.right());
        [f[0] * self.u + s[0] * self.v, f[1] * self.u + s[1] * self.v]
    }

    /// Sets a world velocity (after a crash).
    pub fn set_velocity(&mut self, vel: [f64; 2]) {
        let (f, s) = (self.forward(), self.right());
        self.u = vel[0] * f[0] + vel[1] * f[1];
        self.v = vel[0] * s[0] + vel[1] * s[1];
    }

    /// A crash: world velocity change (xz) and turn rate change (yaw sign). The body leans
    /// and may tip over the side it is pushed to.
    pub fn knock(&mut self, dv: [f64; 2], spin: f64) {
        let (v, right) = (self.velocity(), self.right());
        let push = -(dv[0] * right[0] + dv[1] * right[1]);
        self.set_velocity([v[0] + dv[0], v[1] + dv[1]]);
        self.r -= spin;
        self.loose = 1.0;
        self.lift.kick(&self.spec, push);
        self.chassis.kick(0.0, -push.clamp(-6.0, 6.0) * 0.15);
    }

    /// Ran into something that does not move (lamp, trunk, wall): `n` points out of it, `at`
    /// is where it touched. The speed into it is lost up to a small bounce, a hit off the
    /// middle turns the car around the thing; the car stays on its wheels. Returns the speed
    /// into it (m/s), 0 when moving away.
    pub fn bump(&mut self, n: [f64; 2], at: [f64; 2]) -> f64 {
        let vel = self.velocity();
        let into = -(vel[0] * n[0] + vel[1] * n[1]);
        if into <= 0.0 {
            return 0.0;
        }
        let lever = [at[0] - self.pos[0], at[1] - self.pos[1]];
        let cross = lever[0] * n[1] - lever[1] * n[0];
        let gyr = self.spec.yaw_inertia() / self.spec.mass;
        let push = (1.0 + BOUNCE) * into / (1.0 + cross * cross / gyr);
        self.set_velocity([vel[0] + n[0] * push, vel[1] + n[1] * push]);
        self.r = (self.r + cross * push / gyr).clamp(-MAX_BUMP_TURN, MAX_BUMP_TURN);
        if into > HARD_BUMP {
            self.loose = 1.0;
        }
        into
    }

    /// Puts the car standing at `pos` facing `yaw`.
    pub fn place(&mut self, pos: [f64; 2], yaw: f64) {
        self.pos = pos;
        self.yaw = yaw;
        (self.u, self.v, self.r, self.steer) = (0.0, 0.0, 0.0, 0.0);
        self.loose = 0.0;
        self.chassis = Chassis::default();
        self.lift = Lift::default();
    }

    /// One frame with `c`; `ground`: road heights under the wheels (front +x, front -x,
    /// rear +x, rear -x), NAN where there is none.
    pub fn step(&mut self, dt: f64, c: Controls, ground: [f64; 4]) {
        if dt <= 0.0 {
            return;
        }
        let h = dt / SUBSTEPS as f64;
        let grip = self.lift.grip();
        let mut sum = [0.0; 2];
        for _ in 0..SUBSTEPS {
            let a = if self.lift.upset() || grip <= 0.0 {
                self.slide(h)
            } else {
                self.drive(h, c, grip)
            };
            sum = [
                sum[0] + a[0] / SUBSTEPS as f64,
                sum[1] + a[1] / SUBSTEPS as f64,
            ];
            let vel = self.velocity();
            self.pos = [self.pos[0] + vel[0] * h, self.pos[1] + vel[1] * h];
            self.yaw -= self.r * h;
        }
        (self.ax, self.ay) = (sum[0], sum[1]);
        let on_ground = self.lift.contact();
        self.chassis.step(
            &self.spec,
            if on_ground { self.ax } else { 0.0 },
            if on_ground { self.ay } else { 0.0 },
            dt,
        );
        let speed = self.u.hypot(self.v);
        self.lift.step(&self.spec, ground, self.ay, speed, dt);
    }

    /// Sliding without grip (in the air, on the side or roof): only drag, or scraping.
    fn slide(&mut self, h: f64) -> [f64; 2] {
        if self.lift.contact() {
            let speed = self.u.hypot(self.v);
            let k = if speed > 1e-6 {
                (speed - SCRAPE * h).max(0.0) / speed
            } else {
                0.0
            };
            (self.u, self.v) = (self.u * k, self.v * k);
            self.r *= (-3.0 * h).exp();
        } else {
            self.r *= (-0.5 * h).exp();
        }
        self.steer = 0.0;
        (self.wheelspin, self.skid) = (0.0, 0.0);
        [0.0, 0.0]
    }

    /// Drive, brake and steer for one substep `h` with tyre `grip` (0..1); returns the
    /// accelerations forward and to the right.
    fn drive(&mut self, h: f64, c: Controls, grip: f64) -> [f64; 2] {
        let s = self.spec.clone();
        let (m, l, cg) = (s.mass, s.wheelbase, s.cg);
        let wet_scale = 1.0 - 0.22 * self.wet.clamp(0.0, 1.0);
        let snow_scale = 1.0 - 0.38 * self.snow.clamp(0.0, 1.0);
        let mu = s.grip * grip * wet_scale.min(snow_scale);
        // Weight on each axle, shifted by the last forward acceleration.
        let shift = (self.ax * cg / l).clamp(-0.4 * G, 0.4 * G);
        let nf = (m * (G * 0.5 - shift)).max(0.05 * m * G);
        let nr = (m * (G * 0.5 + shift)).max(0.05 * m * G);
        let fx = self.long_force(c, mu, nf, nr);
        self.steer_to(c.steer, h);
        let (a, b) = (l * 0.5, l * 0.5);
        let speed = self.u.abs();
        let grip_at = |slip: f64, n: f64, used: f64, bias: f64| {
            let ratio = (used / (mu * n).max(1.0)).clamp(-0.94, 0.94);
            let room = (1.0 - ratio * ratio).max(0.12).sqrt();
            -mu * bias * n * room * (slip / PEAK_SLIP).tanh()
        };
        let cut = |x: f64| x.max(0.3);
        let slip_f = (self.v + a * self.r).atan2(cut(speed)) - self.steer * self.u.signum();
        let slip_r = (self.v - b * self.r).atan2(cut(speed));
        // Braking acts on all four wheels proportionally to axle load; drive acts on driven axles.
        let (used_f, used_r) = if self.braking || (fx * self.u < 0.0) {
            let total_n = (nf + nr).max(1.0);
            (fx * (nf / total_n), fx * (nr / total_n))
        } else {
            let (share_f, share_r) = drive_shares(s.drive);
            (fx * share_f, fx * share_r)
        };
        // Slight rear lateral bias keeps normal driving stable and progressive.
        let fyf = grip_at(slip_f, nf, used_f, 0.98);
        let fyr = grip_at(slip_r, nr, used_r, 1.06);
        let (sn, cs) = self.steer.sin_cos();
        let du = (fx - fyf * sn) / m + self.v * self.r;
        let mut dv = (fyf * cs + fyr) / m - self.u * self.r;
        let mut dr = (a * fyf * cs - b * fyr) / s.yaw_inertia();
        // Gentle ESC: damp excess yaw rate and sideslip relative to the driver's intended turn so
        // wet/snow slides stay progressive and easy to catch by countersteering.
        if speed > KINEMATIC.0 && self.loose < 0.01 {
            let r_kin = self.u * self.steer.tan() / l;
            let r_cap = (mu * G * 0.95) / speed.max(2.0);
            let r_want = r_kin.clamp(-r_cap, r_cap);
            let r_err = self.r - r_want;
            let slip_env = self.wet.max(self.snow).clamp(0.0, 1.0);
            let esc_gain = 2.8 + 1.8 * slip_env;
            dr -= r_err * esc_gain;
            dv -= self.v * (0.9 + 0.8 * slip_env);
        }
        self.u += du * h;
        self.v += dv * h;
        self.r += dr * h;
        // Slowly the car simply follows its wheels (no sliding while parking).
        self.loose = (self.loose - h / LOOSE_S).max(0.0);
        let w = smoothstep(KINEMATIC.0, KINEMATIC.1, speed).max(self.loose.sqrt());
        let follow = self.u * self.steer.tan() / l;
        self.r = follow + (self.r - follow) * w;
        self.v *= w;
        self.skid = self.v.abs();
        [fx / m, (fyf * cs + fyr) / m]
    }

    /// Steering wheel toward `input`; less lock at speed.
    fn steer_to(&mut self, input: f64, h: f64) {
        let loss = STEER_LOSS * (self.u.abs() / super::spec::TOP_MAX).clamp(0.0, 1.0);
        let lock = MAX_STEER * (1.0 - loss) * self.steer_factor.min(1.3);
        let speed = STEER_SPEED * self.steer_factor;
        self.steer = move_toward(self.steer, input.clamp(-1.0, 1.0) * lock, speed * h);
    }

    /// Takes a position, yaw and speed GDScript changed (walls pushed the car out):
    /// the speed scales both velocity parts.
    pub fn sync(&mut self, pos: [f64; 2], yaw: f64, speed: f64) {
        self.pos = pos;
        self.yaw = yaw;
        if (speed - self.u).abs() > 1e-6 {
            if self.u.abs() > 1e-3 && speed.signum() == self.u.signum() {
                let k = (speed / self.u).clamp(0.0, 1.0);
                (self.v, self.r) = (self.v * k, self.r * k);
            }
            self.u = speed;
        }
    }
}

pub(super) fn move_toward(from: f64, to: f64, delta: f64) -> f64 {
    if (to - from).abs() <= delta {
        to
    } else {
        from + (to - from).signum() * delta
    }
}

/// Sign that fades to 0 at a standstill (no jitter around zero).
pub(super) fn smooth_sign(x: f64) -> f64 {
    (x / STAND).clamp(-1.0, 1.0)
}

pub fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}
