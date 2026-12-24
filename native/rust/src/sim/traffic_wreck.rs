//! AI cars hit by the player's car: they leave their lane as a free body (impulse from the
//! closing speed, spin, a hop off the ground), slide out, knock over other cars on the way,
//! rest for a while and then ease back onto their lane.

use super::car_damage::Damage;
use super::traffic::TrafficSim;

/// Half width and half length of a car body (m), like `CarBoxHit.HALF`.
pub const HALF: [f32; 2] = [0.95, 2.05];
/// The player must drive at least this fast into a car (m/s) to knock it away.
pub const RAM_SPEED: f32 = 2.0;
/// Share of the closing speed the hit car takes on.
const KICK: f32 = 1.25;
/// Share of the hitter's whole velocity the hit car takes on top.
const DRAG_ALONG: f32 = 0.15;
const GRAVITY: f32 = 16.0;
/// Deceleration of a sliding car (m/s²) and damping of its spin on the ground (1/s).
const FRICTION: f32 = 11.0;
const SPIN_DAMP: f32 = 2.5;
const MAX_SPIN: f32 = 9.0;
/// No car is thrown faster than this (m/s), so the hardest hit slides about 20 m.
const MAX_THROW: f32 = 20.0;
const MAX_HOP: f32 = 5.5;
const MAX_ROLL: f32 = 0.7;
/// Time lying around (s), then time to ease back onto the lane (s).
const REST: f32 = 6.0;
/// A written-off car smokes this long before it is towed away (and comes back repaired).
const REST_WRITTEN_OFF: f32 = 25.0;
const BACK: f32 = 2.5;
/// A sliding car knocks others over above this speed (m/s).
const CHAIN_SPEED: f32 = 4.0;
/// Radius with which a sliding wreck stays out of building walls (m).
const WALL_RADIUS: f32 = 1.2;

#[derive(Clone, Copy, Debug)]
pub struct Wreck {
    pub pos: [f32; 2],
    pub yaw: f32,
    pub vel: [f32; 2],
    pub spin: f32,
    pub lift: f32,
    pub vy: f32,
    pub roll: f32,
    roll_rate: f32,
    age: f32,
    rest: f32,
}

impl Wreck {
    fn step(&mut self, dt: f32) {
        self.age += dt;
        self.pos = [
            self.pos[0] + self.vel[0] * dt,
            self.pos[1] + self.vel[1] * dt,
        ];
        self.yaw += self.spin * dt;
        let airborne = self.lift > 0.0 || self.vy > 0.0;
        if airborne {
            self.vy -= GRAVITY * dt;
            self.lift = (self.lift + self.vy * dt).max(0.0);
            self.roll = (self.roll + self.roll_rate * dt).clamp(-MAX_ROLL, MAX_ROLL);
            if self.lift <= 0.0 {
                // One small bounce after a hard landing.
                self.vy = if self.vy < -4.0 { -self.vy * 0.25 } else { 0.0 };
            }
            return;
        }
        self.roll *= (-6.0 * dt).exp();
        self.spin *= (-SPIN_DAMP * dt).exp();
        let speed = len(self.vel);
        let left = (speed - FRICTION * dt).max(0.0);
        let k = if speed > 1e-5 { left / speed } else { 0.0 };
        self.vel = [self.vel[0] * k, self.vel[1] * k];
    }

    /// 0 while lying, rising to 1 while the car eases back onto its lane.
    fn back(&self) -> f32 {
        let t = ((self.age - self.rest) / BACK).clamp(0.0, 1.0);
        t * t * (3.0 - 2.0 * t)
    }

    /// Lies at least `s` more seconds (the fire brigade is at work).
    pub fn hold(&mut self, s: f32) {
        self.rest = self.rest.max(self.age + s);
    }

    /// Resting for a while already: a call is over, or nobody could come.
    pub fn waited_long(&self) -> bool {
        self.age > REST
    }

    /// Still tumbling: the player's car passes instead of being pushed out.
    pub fn flying(&self) -> bool {
        len(self.vel) > 1.5 || self.lift > 0.1
    }
}

/// How a car is shown and collides right now.
#[derive(Clone, Copy, Debug)]
pub struct Pose {
    pub at: [f32; 2],
    pub yaw: f32,
    pub lift: f32,
    pub roll: f32,
}

fn len(v: [f32; 2]) -> f32 {
    (v[0] * v[0] + v[1] * v[1]).sqrt()
}

fn dot(a: [f32; 2], b: [f32; 2]) -> f32 {
    a[0] * b[0] + a[1] * b[1]
}

/// Normal from box `b` to box `a` and the overlap depth (separating axis test); `ha`, `hb`
/// half width and half length of each box.
pub fn overlap_sized(
    a: [f32; 2],
    a_yaw: f32,
    ha: [f32; 2],
    b: [f32; 2],
    b_yaw: f32,
    hb: [f32; 2],
) -> Option<([f32; 2], f32)> {
    let d = [a[0] - b[0], a[1] - b[1]];
    if len(d) > len(ha) + len(hb) {
        return None;
    }
    let axes = |yaw: f32| {
        let f = [yaw.sin(), yaw.cos()];
        [[f[1], -f[0]], f]
    };
    let (aa, ab) = (axes(a_yaw), axes(b_yaw));
    let radius = |ax: &[[f32; 2]; 2], h: [f32; 2], n: [f32; 2]| {
        h[0] * dot(ax[0], n).abs() + h[1] * dot(ax[1], n).abs()
    };
    let mut best = (f32::INFINITY, [0.0, 0.0]);
    for n in [aa[0], aa[1], ab[0], ab[1]] {
        let depth = radius(&aa, ha, n) + radius(&ab, hb, n) - dot(d, n).abs();
        if depth <= 0.0 {
            return None;
        }
        if depth < best.0 {
            let n = if dot(d, n) >= 0.0 { n } else { [-n[0], -n[1]] };
            best = (depth, n);
        }
    }
    Some((best.1, best.0))
}

/// [`overlap_sized`] of two average cars.
pub fn overlap(a: [f32; 2], a_yaw: f32, b: [f32; 2], b_yaw: f32) -> Option<([f32; 2], f32)> {
    overlap_sized(a, a_yaw, HALF, b, b_yaw, HALF)
}

/// The body that drives into others: its half size and mass.
#[derive(Clone, Copy, Debug)]
pub struct Hitter {
    pub half: [f32; 2],
    pub mass: f32,
}

impl Default for Hitter {
    fn default() -> Self {
        Hitter {
            half: HALF,
            mass: super::traffic_build::MASS,
        }
    }
}

/// What the hitter got back from all cars it hit in one step.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Rebound {
    /// Hardest closing speed (m/s), 0 without a hit.
    pub closing: f32,
    /// Change of the hitter's velocity (xz, m/s) and turn rate (rad/s, yaw sign).
    pub dv: [f32; 2],
    pub spin: f32,
}

impl TrafficSim {
    /// Display and collision pose of car `i`: its lane pose, or where it was knocked to.
    pub fn pose(&self, i: usize) -> Pose {
        let f = &self.follow[i];
        let (c, h) = (f.center(), f.heading());
        let lane_yaw = h[0].atan2(h[1]);
        let Some(w) = &self.wrecks[i] else {
            return Pose {
                at: c,
                yaw: lane_yaw,
                lift: 0.0,
                roll: 0.0,
            };
        };
        let t = w.back();
        let tau = std::f32::consts::TAU;
        let turn = (lane_yaw - w.yaw + tau / 2.0).rem_euclid(tau) - tau / 2.0;
        Pose {
            at: [
                w.pos[0] + (c[0] - w.pos[0]) * t,
                w.pos[1] + (c[1] - w.pos[1]) * t,
            ],
            yaw: w.yaw + turn * t,
            lift: w.lift,
            roll: w.roll,
        }
    }

    fn velocity(&self, i: usize) -> [f32; 2] {
        if let Some(w) = &self.wrecks[i] {
            return w.vel;
        }
        let h = self.follow[i].heading();
        let s = self.drivers[i].speed as f32;
        [h[0] * s, h[1] * s]
    }

    /// Knocks every car away that an average car at `at` moving with `vel` drives into,
    /// except `skip`. Returns the hardest closing speed (m/s), 0 without a hit.
    pub fn ram(&mut self, at: [f32; 2], yaw: f32, vel: [f32; 2], skip: Option<usize>) -> f32 {
        let hitter = match skip {
            Some(k) => Hitter {
                half: self.builds[k].half,
                mass: self.builds[k].mass,
            },
            None => Hitter::default(),
        };
        self.ram_by(at, yaw, vel, skip, hitter).closing
    }

    /// Like [`Self::ram`] for a body of size and mass `hitter`: momentum is shared by mass,
    /// so a light car bounces off a bus and a bus throws a car far.
    pub fn ram_by(
        &mut self,
        at: [f32; 2],
        yaw: f32,
        vel: [f32; 2],
        skip: Option<usize>,
        hitter: Hitter,
    ) -> Rebound {
        let mut out = Rebound::default();
        for i in 0..self.drivers.len() {
            if Some(i) == skip {
                continue;
            }
            let p = self.pose(i);
            let (half, mass) = (self.builds[i].half, self.builds[i].mass);
            let Some((n, depth)) = overlap_sized(p.at, p.yaw, half, at, yaw, hitter.half) else {
                continue;
            };
            let own = self.velocity(i);
            let closing = dot([vel[0] - own[0], vel[1] - own[1]], n);
            if dot(vel, n) < RAM_SPEED || closing < RAM_SPEED {
                continue;
            }
            // Momentum shared by mass, with some bounce (KICK keeps equal cars as before).
            let total = hitter.mass + mass;
            let throw = closing * KICK * 2.0 * hitter.mass / total;
            let back = closing * KICK * 2.0 * mass / total;
            let f = [p.yaw.sin(), p.yaw.cos()];
            let arm = dot([at[0] - p.at[0], at[1] - p.at[1]], f).clamp(-half[1], half[1]);
            let side = dot(n, [f[1], -f[0]]);
            let spin = (arm * side * throw * 0.22).clamp(-MAX_SPIN, MAX_SPIN);
            let tilt = if side >= 0.0 { -1.0 } else { 1.0 };
            self.damage[i].hit(p.at, p.yaw, at, throw);
            match skip {
                None => self.player_damage.hit(at, yaw, p.at, back * 0.6),
                Some(k) => self.damage[k].hit(at, yaw, p.at, back * 0.6),
            }
            let written_off = self.damage[i].written_off();
            let drag = DRAG_ALONG * (hitter.mass / mass).min(2.0);
            self.wrecks[i] = Some(Wreck {
                pos: [p.at[0] + n[0] * depth, p.at[1] + n[1] * depth],
                yaw: p.yaw,
                vel: [
                    own[0] + n[0] * throw + vel[0] * drag,
                    own[1] + n[1] * throw + vel[1] * drag,
                ],
                spin,
                lift: p.lift,
                vy: (throw * 0.22).min(MAX_HOP),
                roll: p.roll,
                roll_rate: tilt * throw * 0.09 * side.abs(),
                age: 0.0,
                rest: if written_off { REST_WRITTEN_OFF } else { REST },
            });
            if let Some(w) = self.wrecks[i].as_mut() {
                let k = (MAX_THROW / len(w.vel).max(1e-5)).min(1.0);
                w.vel = [w.vel[0] * k, w.vel[1] * k];
            }
            self.drivers[i].speed = 0.0;
            self.moved[i] = true;
            // The hitter is pushed back along the normal and turned about its centre.
            let lever = [p.at[0] - at[0], p.at[1] - at[1]];
            let cross = lever[0] * n[1] - lever[1] * n[0];
            out.dv = [out.dv[0] - n[0] * back * 0.5, out.dv[1] - n[1] * back * 0.5];
            out.spin += (cross * back * 0.08).clamp(-3.0, 3.0);
            out.closing = out.closing.max(closing);
        }
        out
    }

    /// Moves all knocked cars; fast ones knock over what they slide into.
    pub(super) fn step_wrecks(&mut self, delta: f32) {
        let mut fast = Vec::new();
        for i in 0..self.wrecks.len() {
            let Some(w) = self.wrecks[i].as_mut() else {
                continue;
            };
            let before = w.pos;
            w.step(delta);
            let to = self.walls.slide(before, w.pos, WALL_RADIUS).at;
            if to != w.pos {
                self.bounce(i, to);
            }
            let Some(w) = self.wrecks[i].as_mut() else {
                continue;
            };
            self.moved[i] = true;
            if w.age >= w.rest + BACK {
                self.wrecks[i] = None;
                if self.damage[i].written_off() {
                    self.damage[i] = Damage::default();
                }
            } else if len(w.vel) > CHAIN_SPEED {
                fast.push((i, w.pos, w.yaw, w.vel));
            }
        }
        for (i, at, yaw, vel) in fast {
            if self.ram(at, yaw, vel, Some(i)) > 0.0
                && let Some(w) = self.wrecks[i].as_mut()
            {
                w.vel = [w.vel[0] * 0.6, w.vel[1] * 0.6];
            }
        }
    }

    /// A wall pushed knocked car `i` to `to`: take the spot and bounce off.
    pub fn bounce(&mut self, i: usize, to: [f32; 2]) {
        let Some(w) = self.wrecks.get_mut(i).and_then(Option::as_mut) else {
            return;
        };
        let d = [to[0] - w.pos[0], to[1] - w.pos[1]];
        let l = len(d);
        w.pos = to;
        if l < 1e-5 {
            return;
        }
        let n = [d[0] / l, d[1] / l];
        let into = dot(w.vel, n);
        if into < 0.0 {
            w.vel = [w.vel[0] - 1.35 * into * n[0], w.vel[1] - 1.35 * into * n[1]];
        }
    }
}

#[cfg(test)]
mod tests {
    use super::super::driver::Driver;
    use super::super::follow::Follow;
    use super::super::lanes::LaneNet;
    use super::super::rng::GodotRng;
    use super::super::router::LaneRouter;
    use super::*;
    use std::sync::Arc;

    /// One car at the origin of an empty network, shown facing +z.
    fn sim() -> TrafficSim {
        let net = Arc::new(LaneNet::default());
        let router = LaneRouter::with_goals(net.clone(), Vec::new());
        let mut s = TrafficSim::new(net, router, GodotRng::new(1));
        s.drivers.push(Driver::idle(0));
        s.follow.push(Follow::at([0.0, 0.0], [0.0, 1.0]));
        s.moved.push(false);
        s.wrecks.push(None);
        s.damage.push(Damage::default());
        s.builds.push(Default::default());
        s
    }

    fn run(s: &mut TrafficSim, seconds: f32) {
        for _ in 0..(seconds * 60.0) as usize {
            s.step_wrecks(1.0 / 60.0);
        }
    }

    fn knocked_distance(speed: f32) -> f32 {
        let mut s = sim();
        assert!(s.ram([0.0, -3.9], 0.0, [0.0, speed], None) > 0.0);
        run(&mut s, 4.0);
        s.pose(0).at[1]
    }

    #[test]
    fn faster_hits_throw_the_car_further() {
        let (slow, fast) = (knocked_distance(6.0), knocked_distance(22.0));
        assert!(slow > 1.0, "{slow}");
        assert!(fast > slow * 3.0, "{slow} {fast}");
    }

    #[test]
    fn creeping_up_does_not_knock() {
        let mut s = sim();
        assert_eq!(s.ram([0.0, -3.9], 0.0, [0.0, 1.0], None), 0.0);
        assert!(s.wrecks[0].is_none());
    }

    #[test]
    fn driving_away_does_not_knock() {
        let mut s = sim();
        assert_eq!(s.ram([0.0, -3.9], 0.0, [0.0, -15.0], None), 0.0);
    }

    #[test]
    fn off_centre_hit_spins() {
        let mut s = sim();
        s.ram([2.7, 1.5], -std::f32::consts::FRAC_PI_2, [-15.0, 0.0], None);
        assert!(s.wrecks[0].unwrap().spin.abs() > 1.0);
    }

    #[test]
    fn hops_lands_and_returns_to_the_lane() {
        let mut s = sim();
        s.ram([0.0, -3.9], 0.0, [0.0, 20.0], None);
        run(&mut s, 0.2);
        assert!(s.pose(0).lift > 0.3);
        run(&mut s, 4.0);
        assert_eq!(s.pose(0).lift, 0.0);
        run(&mut s, REST + BACK);
        assert!(s.wrecks[0].is_none());
        assert_eq!(s.pose(0).at, [0.0, 0.0]);
    }

    #[test]
    fn a_written_off_car_lies_longer_and_comes_back_repaired() {
        let mut s = sim();
        s.damage[0].total = 0.9;
        s.ram([0.0, -3.9], 0.0, [0.0, 20.0], None);
        assert!(s.player_damage.total > 0.0);
        run(&mut s, REST + BACK + 1.0);
        assert!(s.wrecks[0].is_some());
        run(&mut s, REST_WRITTEN_OFF);
        assert!(s.wrecks[0].is_none());
        assert_eq!(s.damage[0].total, 0.0);
    }

    #[test]
    fn a_wall_stops_the_slide() {
        let mut s = sim();
        s.ram([0.0, -3.9], 0.0, [0.0, 20.0], None);
        let before = s.wrecks[0].unwrap();
        s.bounce(0, [before.pos[0], before.pos[1] - 0.5]);
        assert!(s.wrecks[0].unwrap().vel[1] < 0.0);
    }
}
