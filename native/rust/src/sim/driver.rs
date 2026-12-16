//! Driving logic of an AI car like `LaneDriver` (src/world/traffic/lanes/lane_driver.gd) with
//! the constants from `VehicleDriver`. Computed in f64 like GDScript.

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

pub const CRUISE_FACTOR: (f64, f64) = (0.85, 1.0);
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
        };
        d.factor = r.rng.randf_range(CRUISE_FACTOR.0, CRUISE_FACTOR.1);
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

    /// Vehicle centre (xz), between the old and the new lane during a lane change.
    pub fn position(&self, net: &LaneNet) -> [f32; 2] {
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

    /// Ein Schritt (`LaneDriver.update`).
    pub fn update(&mut self, delta: f64, lead_gap: f64, w: &mut World) {
        let net = w.net;
        self.last_gap = lead_gap;
        if self.shift_t < 1.0 {
            self.shift_t = (self.shift_t + delta / SHIFT_TIME).min(1.0);
        }
        let p = &net.pieces[self.piece as usize];
        let mut target = self.cruise;
        if self.next_piece >= 0 {
            let slow = net.pieces[self.next_piece as usize].speed * self.factor;
            let rest = (p.length as f64 - self.s - 0.5 * self.length).max(0.0);
            target = target.min((slow * slow + 2.0 * DECEL * rest).sqrt());
        }
        let stop = self.must_stop(w) || self.wait_at_junction(w);
        if stop {
            target = target.min((2.0 * DECEL * self.distance_to_stop(net)).sqrt());
        }
        if lead_gap < QUEUE_GAP {
            self.ghost = false;
        }
        if lead_gap < f64::INFINITY && !self.ghost {
            target = target.min(Self::brake_target(lead_gap));
        }
        self.braking = target < self.speed - STOP_EPSILON;
        let rate = if target > self.speed { ACCEL } else { DECEL };
        self.speed = move_toward(self.speed, target, rate * delta);
        // Coarse steps would otherwise overshoot the minimum gap or the stop line.
        let mut room = f64::INFINITY;
        if lead_gap < f64::INFINITY && !self.ghost {
            room = (lead_gap - MIN_GAP).max(0.0);
        }
        if stop && p.kind == Kind::Lane {
            room = room.min(self.distance_to_stop(net));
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
        self.count_stuck(delta, stop, lead_gap < QUEUE_GAP, &mut r, net);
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
