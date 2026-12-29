//! Force along the car: engine power within traction, brakes, drag.

use super::body::{Body, COAST, Controls, MAX_REVERSE, STAND, move_toward, smooth_sign};
use super::spec::Drive;

impl Body {
    /// Force along the car (N): drive within power and traction, brakes, drag.
    pub(super) fn long_force(&mut self, c: Controls, mu: f64, nf: f64, nr: f64) -> f64 {
        let s = &self.spec;
        let m = s.mass;
        let u = self.u;
        let (share_f, share_r) = drive_shares(s.drive);
        let traction = mu * (nf * share_f.min(1.0).ceil() + nr * share_r.min(1.0).ceil());
        let brake = s.brake * self.brake_factor * m;
        let drag_k = (0.15 * m * super::spec::G) / (s.top * s.top);
        let mut f = -drag_k * u * u.abs();
        let mut gas = 0.0;
        self.braking = false;
        if c.brake {
            f = -brake * smooth_sign(u);
            self.braking = true;
        } else if c.throttle > 0.0 && u < -STAND || c.throttle < 0.0 && u > STAND {
            f -= brake * c.throttle.abs() * u.signum();
            self.braking = true;
        } else if c.throttle > 0.0 && u < self.limit {
            gas = c.throttle * self.accel_factor;
        } else if c.throttle < 0.0 && u > -MAX_REVERSE {
            gas = c.throttle * 0.6;
        } else {
            // Rolling resistance and regenerative coasting only when coasting.
            f -= COAST * m * smooth_sign(u);
        }
        if u > self.limit + 0.3 {
            f = f.min(-brake * 0.5);
        }
        if gas != 0.0 {
            // Electric motors deliver full launch torque from standstill.
            let want = gas * s.power / u.abs().max(2.0);
            let slip = self.wet.max(self.snow).clamp(0.0, 1.0);
            if slip > 0.05 {
                // Wet/snow traction control trims excess torque to preserve lateral grip.
                let steer_frac = (self.steer.abs() / super::body::MAX_STEER).clamp(0.0, 1.0);
                let tcs_cap = traction * (0.90 - 0.06 * slip - 0.14 * steer_frac * slip);
                let excess = ((want.abs() / tcs_cap.max(1.0)) - 1.0).max(0.0);
                self.wheelspin = (excess * 0.15).clamp(0.0, 0.15);
                f += want.clamp(-tcs_cap, tcs_cap);
            } else {
                self.wheelspin = ((want.abs() / traction.max(1.0)) - 1.0).clamp(0.0, 1.0);
                f += want.clamp(-traction, traction);
            }
        } else {
            self.wheelspin = 0.0;
        }
        // Brakes and coasting never push the car backwards.
        if !c.brake && gas == 0.0 && u.abs() < STAND && c.throttle.abs() < 0.01 {
            self.u = move_toward(u, 0.0, COAST * 0.1);
            return 0.0;
        }
        f.clamp(-mu * (nf + nr) * 1.1, mu * (nf + nr) * 1.1)
    }
}

/// Share of the drive force on the front and rear axle.
pub(super) fn drive_shares(d: Drive) -> (f64, f64) {
    match d {
        Drive::Front => (1.0, 0.0),
        Drive::Rear => (0.0, 1.0),
        Drive::All => (0.5, 0.5),
    }
}
