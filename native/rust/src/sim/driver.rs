//! Driving logic of an AI car like `LaneDriver` (src/world/traffic/lanes/lane_driver.gd) with
//! the constants from `VehicleDriver`. Computed in f64 like GDScript.

use super::crowd_traits::{self, Drive};
use super::driver_idm;
use super::gate::Gate;
use super::lanes::{Kind, LaneNet};
use super::lights::{Light, Lights};
use super::rng::GodotRng;
use super::router::{LaneRouter, RouteState};

pub const ACCEL: f64 = 3.0;
pub const DECEL: f64 = 4.5;
pub const CAR_LENGTH: f64 = 4.0;
pub const MIN_GAP: f64 = 2.5;
pub const LEAD_RANGE: f64 = 18.0;
pub const LEAD_WIDTH: f64 = 1.7;
pub const STUCK_TIME: f64 = 5.0;
pub const STUCK_SPEED: f64 = 0.1;
/// Stop line before the lane end at lights and zebras (`VehicleDriver.STOP_LINE_BACK`).
/// A front this far beyond the stop line counts as past it (`VehicleDriver.PAST_LINE`).
pub const PAST_LINE: f64 = 0.5;
pub const STOP_LINE_BACK: f64 = 1.0 + 3.0 + 0.8 + 0.5;
/// Standing this close behind the car ahead is a queue, not stuck (no ghosting through it).
pub const QUEUE_GAP: f64 = 2.0 * MIN_GAP;
pub const STOP_EPSILON: f64 = 0.05;
pub const YELLOW_SAFETY: f64 = 1.0;

/// Wanted share of the speed limit now comes from the driver's character
/// ([`crowd_traits::driver`]); this range was the old random roll.
pub const CRUISE_FACTOR: (f64, f64) = (0.85, 1.0);
/// Below this speed (m/s) a car counts as standing for the reaction delay.
const STANDING: f64 = 0.3;
/// Keep this far (m) before the end of a junction link when people are on the crossing
/// right after it.
const YIELD_BACK: f64 = 0.5;
pub const RESPAWN_TIME: f64 = 25.0;
pub const GATE_MARGIN: f64 = 3.0;
pub const SHIFT_TIME: f64 = 2.5;
pub const SHIFT_REST: f64 = 15.0;
pub const SHIFT_GAP: f64 = 20.0;
pub const SHIFT_SLOW: f64 = 0.95;

/// Everything a car reads from or changes in the city during a step.
pub struct World<'a> {
    pub net: &'a LaneNet,
    pub router: &'a LaneRouter,
    pub lights: &'a Lights,
    pub crosswalks: &'a [bool],
    pub gate: &'a mut Gate,
    pub rng: &'a mut GodotRng,
    pub now_ms: i64,
}

/// What route choice needs, without mutably borrowing the whole world.
pub struct Route<'a> {
    pub router: &'a LaneRouter,
    pub gate: &'a mut Gate,
    pub rng: &'a mut GodotRng,
}

#[derive(Clone, Debug)]
pub struct Driver {
    pub id: i64,
    pub s: f64,
    pub speed: f64,
    pub braking: bool,
    pub cruise: f64,
    pub stuck: f64,
    pub ghost: bool,
    pub piece: i32,
    pub next_piece: i32,
    pub factor: f64,
    pub pieces_done: i64,
    pub goal: i32,
    pub respawns: i64,
    pub watched: bool,
    pub held: i32,
    pub shift_from: i32,
    pub shift_t: f64,
    pub last_gap: f64,
    /// Body length in m (buses are longer than [`CAR_LENGTH`]).
    pub length: f64,
    /// Time (s) still to react before pulling away from standing.
    pub react: f64,
    /// Sideways offset from the lane centre (m, positive = right of the heading) and its
    /// speed; eased towards `swerve` around obstacles ([`super::swerve`]).
    pub nudge: f64,
    pub nudge_v: f64,
    pub swerve: f32,
}

/// `Math::move_toward`.
fn move_toward(from: f64, to: f64, delta: f64) -> f64 {
    if (to - from).abs() <= delta {
        to
    } else {
        from + (to - from).signum() * delta
    }
}

/// `smoothstep(0, 1, x)`.
fn smoothstep01(x: f64) -> f64 {
    let s = x.clamp(0.0, 1.0);
    s * s * (3.0 - 2.0 * s)
}

impl Driver {
    /// A standing driver without a route (tests).
    #[cfg(test)]
    pub fn idle(id: i64) -> Self {
        Driver {
            id,
            s: 0.0,
            speed: 0.0,
            braking: false,
            cruise: 0.0,
            stuck: 0.0,
            ghost: false,
            piece: 0,
            next_piece: -1,
            factor: 1.0,
            pieces_done: 0,
            goal: -1,
            respawns: 0,
            watched: false,
            held: -1,
            shift_from: -1,
            shift_t: 1.0,
            last_gap: f64::INFINITY,
            length: CAR_LENGTH,
            react: 0.0,
            nudge: 0.0,
            nudge_v: 0.0,
            swerve: 0.0,
        }
    }

    /// `LaneDriver.setup_lane`. `goal`: goal from an earlier roll of the same driver
    /// (GDScript uses one driver for all rolls when spawning).
    pub fn setup(
        id: i64,
        goal: i32,
        lane: i32,
        start_s: f64,
        r: &mut Route,
        net: &LaneNet,
    ) -> Self {
        let mut d = Driver {
            id,
            s: 0.0,
            speed: 0.0,
            braking: false,
            cruise: 0.0,
            stuck: 0.0,
            ghost: false,
            piece: 0,
            next_piece: -1,
            factor: 1.0,
            pieces_done: 0,
            goal,
            respawns: 0,
            watched: false,
            held: -1,
            shift_from: -1,
            shift_t: 1.0,
            last_gap: f64::INFINITY,
            length: CAR_LENGTH,
            react: 0.0,
            nudge: 0.0,
            nudge_v: 0.0,
            swerve: 0.0,
        };
        d.factor = crowd_traits::driver(id).desire;
        d.enter(lane, start_s, r, net);
        d.speed = d.cruise;
        d
    }

    fn enter(&mut self, p: i32, start_s: f64, r: &mut Route, net: &LaneNet) {
        if self.held >= 0 && self.held != p {
            self.release_gate(r.gate);
        }
        self.piece = p;
        self.s = start_s;
        self.shift_t = 1.0;
        self.ghost = false;
        self.cruise = net.pieces[p as usize].speed * self.factor;
        self.next_piece = self.choose(p, r);
    }

    fn choose(&mut self, p: i32, r: &mut Route) -> i32 {
        r.router.choose(
            RouteState {
                goal: &mut self.goal,
                rng: r.rng,
            },
            p,
        )
    }

    pub fn release_gate(&mut self, gate: &mut Gate) {
        if self.held >= 0 {
            gate.leave(self.held, self.id);
        }
        self.held = -1;
    }

    /// Vehicle centre (xz) as driven: [`Self::lane_position`] plus the sideways offset.
    pub fn position(&self, net: &LaneNet) -> [f32; 2] {
        let c = self.lane_position(net);
        if self.nudge == 0.0 {
            return c;
        }
        let h = self.heading(net);
        let n = self.nudge as f32;
        [c[0] - h[1] * n, c[1] + h[0] * n]
    }

    /// Vehicle centre (xz) on the lane, between the old and the new lane during a lane change.
    pub fn lane_position(&self, net: &LaneNet) -> [f32; 2] {
        let mut v = net.point_at(self.piece as usize, self.s);
        if self.shift_t < 1.0 {
            let ratio = net.pieces[self.shift_from as usize].length as f64
                / (net.pieces[self.piece as usize].length as f64).max(0.01);
            let old = net.point_at(self.shift_from as usize, self.s * ratio);
            let w = smoothstep01(self.shift_t) as f32;
            v = [
                old[0] + (v[0] - old[0]) * w,
                old[1] + (v[1] - old[1]) * w,
                old[2] + (v[2] - old[2]) * w,
            ];
        }
        [v[0], v[2]]
    }

    pub fn height(&self, net: &LaneNet) -> f32 {
        net.point_at(self.piece as usize, self.s)[1]
    }

    pub fn heading(&self, net: &LaneNet) -> [f32; 2] {
        net.heading_at(self.piece as usize, self.s)
    }

    pub fn wants_shift(&self, net: &LaneNet) -> bool {
        let p = &net.pieces[self.piece as usize];
        p.kind == Kind::Lane
            && p.side >= 0
            && self.shift_t >= 1.0
            && !self.ghost
            && self.last_gap < SHIFT_GAP
            && self.speed < self.cruise * SHIFT_SLOW
            && p.length as f64 - self.s > SHIFT_REST
    }

    pub fn shift_to_side(&mut self, r: &mut Route, net: &LaneNet) {
        let old = self.piece;
        let side = net.pieces[old as usize].side;
        let ratio = net.pieces[side as usize].length as f64
            / (net.pieces[old as usize].length as f64).max(0.01);
        if self.held >= 0 {
            self.release_gate(r.gate);
        }
        self.piece = side;
        self.s *= ratio;
        self.shift_from = old;
        self.shift_t = 0.0;
        self.next_piece = self.choose(side, r);
    }

    fn distance_to_stop(&self, net: &LaneNet) -> f64 {
        let p = &net.pieces[self.piece as usize];
        if p.kind != Kind::Lane {
            return 0.0;
        }
        self.to_line(net).max(0.0)
    }

    /// Signed distance of the front to the stop line; negative = past it.
    fn to_line(&self, net: &LaneNet) -> f64 {
        let p = &net.pieces[self.piece as usize];
        let back = if p.light >= 0 || p.cw_in >= 0 {
            STOP_LINE_BACK
        } else {
            0.0
        };
        p.length as f64 - back - self.s - 0.5 * self.length
    }

    fn occupied(w: &World, cw: i32) -> bool {
        cw >= 0 && (cw as usize) < w.crosswalks.len() && w.crosswalks[cw as usize]
    }

    fn must_stop(&self, w: &World) -> bool {
        let net = w.net;
        let p = &net.pieces[self.piece as usize];
        if p.kind != Kind::Lane || p.light < 0 || self.to_line(net) < -PAST_LINE {
            return false;
        }
        let light = w.lights.vehicle(p.light);
        if light == Light::Red {
            return true;
        }
        let mut blocked = Self::occupied(w, p.cw_in);
        if self.next_piece >= 0 {
            let np = &net.pieces[self.next_piece as usize];
            if !np.next.is_empty() {
                blocked = blocked || Self::occupied(w, net.pieces[np.next[0] as usize].cw_out);
            }
        }
        if light == Light::Yellow {
            return blocked
                || self.distance_to_stop(net)
                    > self.speed * self.speed / (2.0 * DECEL) + YELLOW_SAFETY;
        }
        blocked
    }

    fn wait_at_junction(&mut self, w: &mut World) -> bool {
        if self.next_piece < 0 || self.held == self.next_piece {
            return false;
        }
        let p = &w.net.pieces[self.piece as usize];
        if p.kind != Kind::Lane || !w.gate.is_gated(self.next_piece) {
            return false;
        }
        if self.distance_to_stop(w.net) > self.speed * self.speed / (2.0 * DECEL) + GATE_MARGIN {
            return false;
        }
        if w.gate.try_enter(self.next_piece, self.id, w.now_ms) {
            self.held = self.next_piece;
            return false;
        }
        true
    }

    fn brake_target(lead_gap: f64) -> f64 {
        (2.0 * DECEL * (lead_gap - MIN_GAP).max(0.0)).sqrt()
    }

    /// Inside a junction with people on the crossing right after it: room (m) to the
    /// point to wait at; `None` if the way is free.
    fn yield_ahead(&self, w: &World) -> Option<f64> {
        let p = &w.net.pieces[self.piece as usize];
        if p.kind == Kind::Lane || self.next_piece < 0 {
            return None;
        }
        let np = &w.net.pieces[self.next_piece as usize];
        if !Self::occupied(w, np.cw_out) {
            return None;
        }
        let rest = p.length as f64 - self.s - 0.5 * self.length - YIELD_BACK;
        (rest > 0.0).then_some(rest)
    }

    /// Acceleration after the driver model and the hard speed cap: the car ahead (gap
    /// `lead`), a stop line or waiting point `halt` m ahead, the curve of the next piece.
    fn wanted(
        &self,
        d: &Drive,
        lead: f64,
        closing: f64,
        halt: Option<f64>,
        net: &LaneNet,
    ) -> (f64, f64) {
        let v = self.speed;
        let (mut v0, mut cap) = (self.cruise, self.cruise);
        if self.next_piece >= 0 {
            let p = &net.pieces[self.piece as usize];
            let slow = net.pieces[self.next_piece as usize].speed * self.factor;
            let rest = (p.length as f64 - self.s - 0.5 * self.length).max(0.0);
            v0 = v0.min(driver_idm::curve(slow, rest, d));
            cap = cap.min((slow * slow + 2.0 * DECEL * rest).sqrt());
        }
        let mut a = driver_idm::accel(v, v0, f64::INFINITY, 0.0, d);
        if let Some(h) = halt {
            a = a.min(driver_idm::accel(v, v0, h + d.gap * 0.8, v, d));
            cap = cap.min((2.0 * DECEL * h).sqrt());
        }
        if lead < f64::INFINITY && !self.ghost {
            a = a.min(driver_idm::accel(v, v0, lead - MIN_GAP, closing, d));
            cap = cap.min(Self::brake_target(lead));
        }
        (a, cap)
    }

    /// Ein Schritt (`LaneDriver.update`): smooth following after the driver model
    /// ([`driver_idm`]), with minimum gap and stop line as hard limits.
    pub fn update(&mut self, delta: f64, lead_gap: f64, w: &mut World) {
        let net = w.net;
        let drive = crowd_traits::driver(self.id);
        let closing = driver_idm::closing(lead_gap, self.last_gap, self.speed, delta);
        self.last_gap = lead_gap;
        if self.shift_t < 1.0 {
            self.shift_t = (self.shift_t + delta / SHIFT_TIME).min(1.0);
        }
        let p = &net.pieces[self.piece as usize];
        let stop = self.must_stop(w) || self.wait_at_junction(w);
        let yielding = if stop { None } else { self.yield_ahead(w) };
        let halt = if stop {
            Some(self.distance_to_stop(net))
        } else {
            yielding
        };
        if lead_gap < QUEUE_GAP {
            self.ghost = false;
        }
        let (mut a, cap) = self.wanted(&drive, lead_gap, closing, halt, net);
        // Pulling away from standing only after a moment, so a queue starts one by one.
        if self.speed < STANDING && a > 0.0 {
            self.react -= delta;
            if self.react > 0.0 {
                a = 0.0;
            }
        } else if self.speed < STANDING {
            self.react = drive.react;
        }
        let mut v = (self.speed + a * delta).max(0.0);
        if v > cap {
            v = cap.max(self.speed - DECEL * delta);
        }
        self.braking = v < self.speed - STOP_EPSILON * delta * 10.0;
        self.speed = v;
        // Coarse steps would otherwise overshoot the minimum gap or the stop line.
        let mut room = f64::INFINITY;
        if lead_gap < f64::INFINITY && !self.ghost {
            room = (lead_gap - MIN_GAP).max(0.0);
        }
        if stop && p.kind == Kind::Lane {
            room = room.min(self.distance_to_stop(net));
        }
        if let Some(y) = yielding {
            room = room.min(y);
        }
        let mut step = self.speed * delta;
        if step > room {
            step = room;
            self.speed = room / delta.max(1e-6);
        }
        self.s += step;
        let mut r = Route {
            router: w.router,
            gate: w.gate,
            rng: w.rng,
        };
        let held = stop || yielding.is_some();
        self.count_stuck(delta, held, lead_gap < QUEUE_GAP, &mut r, net);
        self.advance(stop, &mut r, net);
    }

    /// Standing still without a reason to stop: first ghost (ignores the car ahead, but
    /// never when `queued` right behind it), then jump to another lane when unseen.
    fn count_stuck(&mut self, delta: f64, stop: bool, queued: bool, r: &mut Route, net: &LaneNet) {
        if self.speed < STUCK_SPEED && !stop {
            self.stuck += delta;
            self.ghost = self.stuck > STUCK_TIME && !queued;
            if self.stuck > RESPAWN_TIME && !self.watched {
                self.stuck = 0.0;
                self.respawns += 1;
                let lane = r.router.random_lane(r.rng);
                self.enter(lane, 0.0, r, net);
            }
        } else {
            self.stuck = 0.0;
        }
    }

    fn advance(&mut self, stop: bool, r: &mut Route, net: &LaneNet) {
        while self.s >= net.pieces[self.piece as usize].length as f64 {
            let len = net.pieces[self.piece as usize].length as f64;
            if stop {
                self.s = len;
                return;
            }
            if self.next_piece < 0 {
                self.respawns += 1;
                let lane = r.router.random_lane(r.rng);
                self.enter(lane, 0.0, r, net);
                return;
            }
            let rest = self.s - len;
            self.pieces_done += 1;
            self.enter(self.next_piece, rest, r, net);
        }
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;

    use super::super::lanes::Piece;
    use super::*;

    /// One straight lane of `len` m at 13 m/s, followed by a junction link and an exit
    /// lane whose crossing is `cw`.
    fn road(len: f32) -> LaneNet {
        let lane =
            |a: f32, b: f32| Piece::new(Kind::Lane, vec![[0.0, 0.0, a], [0.0, 0.0, b]], 13.0);
        let mut first = lane(0.0, len);
        first.next = vec![1];
        let mut link = Piece::new(
            Kind::Link,
            vec![[0.0, 0.0, len], [0.0, 0.0, len + 12.0]],
            8.0,
        );
        link.next = vec![2];
        let mut exit = lane(len + 12.0, len + 200.0);
        exit.cw_out = 0;
        LaneNet {
            pieces: vec![first, link, exit],
        }
    }

    fn run(
        net: &LaneNet,
        d: &mut Driver,
        steps: usize,
        dt: f64,
        crosswalks: &[bool],
        lead: impl Fn(&Driver, usize) -> f64,
    ) -> Vec<f64> {
        let arc = Arc::new(net.clone());
        let router = LaneRouter::with_goals(arc, Vec::new());
        let (lights, mut gate, mut rng) = (Lights::default(), Gate::default(), GodotRng::new(1));
        let mut speeds = Vec::new();
        for k in 0..steps {
            let mut w = World {
                net,
                router: &router,
                lights: &lights,
                crosswalks,
                gate: &mut gate,
                rng: &mut rng,
                now_ms: (k as f64 * dt * 1000.0) as i64,
            };
            let gap = lead(d, k);
            d.update(dt, gap, &mut w);
            speeds.push(d.speed);
        }
        speeds
    }

    /// Closing up to a standing car: smooth braking (well below the hard limit), never
    /// closer than the minimum gap, stopping a little behind it.
    #[test]
    fn follows_softly_and_keeps_the_gap() {
        let net = road(300.0);
        let mut d = Driver::idle(5);
        (d.cruise, d.factor, d.speed, d.next_piece) = (12.0, 1.0, 12.0, 1);
        let back = 150.0;
        let speeds = run(&net, &mut d, 60 * 30, 1.0 / 60.0, &[false], |d, _| {
            back - d.s - 0.5 * d.length
        });
        let gap = back - d.s - 0.5 * d.length;
        assert!(gap >= MIN_GAP - 1e-6, "gap {gap}");
        assert!(gap < MIN_GAP + 2.0, "stopped far behind: {gap}");
        let worst = speeds
            .windows(2)
            .map(|w| (w[1] - w[0]) * 60.0)
            .fold(0.0, f64::min);
        assert!(worst > -DECEL - 1e-6, "braked {worst}");
        assert!(d.speed < 0.05);
    }

    /// Pulling away when the car ahead leaves: after the reaction delay, gently.
    #[test]
    fn pulls_away_after_a_moment() {
        let net = road(300.0);
        let mut d = Driver::idle(9);
        (d.cruise, d.factor, d.next_piece) = (12.0, 1.0, 1);
        let react = crowd_traits::driver(9).react;
        let dt = 1.0 / 60.0;
        let speeds = run(&net, &mut d, 240, dt, &[false], |d, k| {
            let lead = if k < 30 {
                0.0
            } else {
                (k - 30) as f64 * dt * 6.0
            };
            // Standing just inside the wanted gap until the car ahead leaves.
            MIN_GAP + crowd_traits::driver(9).gap - 0.05 + lead - d.s
        });
        let first = speeds.iter().position(|&v| v > 0.01).unwrap() as f64 * dt;
        assert!(first >= 0.5 + react - 0.05, "pulled away after {first} s");
        let jump = speeds
            .windows(2)
            .map(|w| (w[1] - w[0]) / dt)
            .fold(0.0, f64::max);
        assert!(jump <= crowd_traits::driver(9).accel + 1e-6, "accel {jump}");
    }

    /// In the junction, people on the crossing just after it: wait before it.
    #[test]
    fn waits_in_the_junction_for_people_crossing() {
        let net = road(50.0);
        let mut d = Driver::idle(3);
        (d.piece, d.s, d.cruise, d.factor, d.speed, d.next_piece) = (1, 0.0, 8.0, 1.0, 6.0, 2);
        run(&net, &mut d, 60 * 8, 1.0 / 60.0, &[true], |_, _| {
            f64::INFINITY
        });
        assert_eq!(d.piece, 1, "drove into the people");
        assert!(d.s <= 12.0 - 0.5 * d.length - YIELD_BACK + 1e-6);
        run(&net, &mut d, 60 * 4, 1.0 / 60.0, &[false], |_, _| {
            f64::INFINITY
        });
        assert_eq!(d.piece, 2, "never drove on");
    }
}
