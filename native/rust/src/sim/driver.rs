//! Driving logic of an AI car like `LaneDriver` (src/world/traffic/lanes/lane_driver.gd) with
//! the constants from `VehicleDriver`. Computed in f64 like GDScript.

use super::crowd_traits;
use super::driver_idm;
use super::gate::Gate;
use super::lanes::{Kind, LaneNet};
use super::lights::Lights;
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
    /// Stands still on purpose: breakdown, or an emergency car at the scene.
    pub halt: bool,
    /// Emergency run: goes through red lights ([`super::traffic_services`]).
    pub siren: bool,
    /// Offset to make way for (or squeeze past the cars making way), 0 = none.
    pub aside: f32,
    /// How much quicker this vehicle pulls away and brakes than an average car
    /// ([`crate::vehicle_dynamics::spec::Spec::accel_scale`]); 1 = average.
    pub perf: [f64; 2],
    /// Cars (ids) it drives past although they stand in its way ([`super::knots`]).
    pub past: Vec<i64>,
    /// The car (id) whose turn it waits for at a junction, and for how long (s).
    pub yields: (Option<i64>, f64),
}

/// `Math::move_toward`.
fn move_toward(from: f64, to: f64, delta: f64) -> f64 {
    if (to - from).abs() <= delta {
        to
    } else {
        from + (to - from).signum() * delta
    }
}

impl Driver {
    /// A standing driver without a route.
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
            halt: false,
            siren: false,
            aside: 0.0,
            perf: [1.0, 1.0],
            past: Vec::new(),
            yields: (None, 0.0),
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
        let mut d = Driver::idle(id);
        d.goal = goal;
        d.factor = crowd_traits::driver(id).desire;
        d.enter(lane, start_s, r, net);
        d.speed = d.cruise;
        d
    }

    pub(super) fn enter(&mut self, p: i32, start_s: f64, r: &mut Route, net: &LaneNet) {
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

    pub(super) fn choose(&mut self, p: i32, r: &mut Route) -> i32 {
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

    /// Ein Schritt (`LaneDriver.update`): smooth following after the driver model
    /// ([`driver_idm`]), with minimum gap and stop line as hard limits.
    pub fn update(&mut self, delta: f64, lead_gap: f64, w: &mut World) {
        let net = w.net;
        if self.halt {
            (self.speed, self.stuck, self.braking) = (0.0, 0.0, true);
            return;
        }
        let mut drive = crowd_traits::driver(self.id);
        drive.accel *= self.perf[0];
        drive.brake *= self.perf[1];
        let closing = driver_idm::closing(lead_gap, self.last_gap, self.speed, delta);
        self.last_gap = lead_gap;
        if self.shift_t < 1.0 {
            self.shift_t = (self.shift_t + delta / SHIFT_TIME).min(1.0);
        }
        let p = &net.pieces[self.piece as usize];
        let stop = self.must_wait(delta, w);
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
