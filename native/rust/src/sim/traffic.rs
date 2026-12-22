//! All AI cars of a city like `VehicleTraffic.step` and `LaneShift`
//! (src/world/vehicles/vehicle_traffic.gd, src/world/traffic/lanes/lane_shift.gd):
//! spawning, gaps, lane changes and step in exactly the order of the GDScript version.

use std::collections::HashMap;
use std::sync::Arc;

use super::car_damage::Damage;
use super::driver::{CAR_LENGTH, Driver, LEAD_RANGE, LEAD_WIDTH, Route, World};
use super::follow::Follow;
use super::gate::Gate;
use super::lanes::LaneNet;
use super::lights::Lights;
use super::rng::GodotRng;
use super::road::RoadGrid;
use super::router::LaneRouter;
use super::swerve::{self, Scene};
use super::traffic_wreck::Wreck;
use crate::car_gaps::{gap, pair_gap};

pub const MIN_SPAWN_DISTANCE: f32 = 8.0;
pub const SPAWN_TRIES: usize = 40;
/// Lane change only every n-th step (`LaneShift.EVERY`), distances behind/ahead.
pub const SHIFT_EVERY: u64 = 10;
pub const SHIFT_BACK: f64 = 10.0;
pub const SHIFT_AHEAD: f64 = 14.0;
/// `ActivityLevel`: levels and tick of the coarse one.
pub const FULL: u8 = 0;
pub const COARSE: u8 = 1;
pub const SLEEP: u8 = 2;
pub const COARSE_EVERY: u64 = 4;

pub struct TrafficSim {
    pub net: Arc<LaneNet>,
    pub router: LaneRouter,
    pub lights: Lights,
    pub gate: Gate,
    pub crosswalks: Vec<bool>,
    pub rng: GodotRng,
    pub drivers: Vec<Driver>,
    /// Road surface for posing; empty = GDScript does the posing.
    pub road: RoadGrid,
    /// Road surface lies this far above the lane (`StreetMesher.Y_OFFSET`).
    pub road_offset: f64,
    /// Whether the car was computed in the last step (set the pose again).
    pub moved: Vec<bool>,
    /// Display pose per car ([`Follow`], display only).
    pub follow: Vec<Follow>,
    /// Per car: knocked off its lane by the player ([`super::traffic_wreck`]).
    pub wrecks: Vec<Option<Wreck>>,
    /// Per car and for the player's car: dents and how wrecked it is.
    pub damage: Vec<Damage>,
    /// Per car: size, mass, driving data and body springs ([`super::traffic_build`]).
    pub builds: Vec<super::traffic_build::Build>,
    pub player_damage: Damage,
    /// Building walls sliding wrecks stop at.
    pub walls: super::walls::Walls,
    /// Parked cars at the kerb (passed around, [`super::swerve`]).
    pub parked: super::swerve::Parked,
    /// People on the roadway the cars brake for ([`super::traffic_people`]).
    pub people: Vec<[f32; 2]>,
    /// The player's car and what each car signals ([`super::traffic_react`]).
    pub player: Option<super::traffic_react::PlayerCar>,
    pub signals: Vec<super::traffic_react::Signal>,
    /// Whether some car met the player driving against its lane in the last step.
    pub wrong_way: bool,
    next_id: i64,
    frame: u64,
    pub shifts: i64,
}

impl TrafficSim {
    pub fn new(net: Arc<LaneNet>, router: LaneRouter, rng: GodotRng) -> Self {
        Self {
            net,
            router,
            lights: Lights::default(),
            gate: Gate::default(),
            crosswalks: Vec::new(),
            rng,
            drivers: Vec::new(),
            road: RoadGrid::default(),
            road_offset: 0.0,
            moved: Vec::new(),
            follow: Vec::new(),
            wrecks: Vec::new(),
            damage: Vec::new(),
            builds: Vec::new(),
            player_damage: Damage::default(),
            walls: Default::default(),
            parked: Default::default(),
            people: Vec::new(),
            player: None,
            signals: Vec::new(),
            wrong_way: false,
            next_id: 0,
            frame: 0,
            shifts: 0,
        }
    }

    /// `VehicleTraffic.spawn_lanes`: up to `count` cars; returns per new car the
    /// colour index (`VehicleParts.random_color`, `colors` colours).
    pub fn spawn(&mut self, count: usize, colors: i32) -> Vec<i32> {
        let mut out = Vec::new();
        if self.net.pieces.is_empty() {
            return out;
        }
        let net = self.net.clone();
        for _ in 0..count {
            let mut fits = None;
            let mut goal = -1;
            for _ in 0..SPAWN_TRIES {
                let lane = self.router.random_lane(&mut self.rng);
                if lane < 0 {
                    continue;
                }
                let start = self.rng.randf() * net.pieces[lane as usize].length as f64;
                let mut r = Route {
                    router: &self.router,
                    gate: &mut self.gate,
                    rng: &mut self.rng,
                };
                let d = Driver::setup(self.next_id, goal, lane, start, &mut r, &net);
                goal = d.goal;
                let ok = self.fits(&d);
                fits = Some((d, ok));
                if ok {
                    break;
                }
            }
            if let Some((d, true)) = fits {
                let mut f = Follow::default();
                f.update(&net, d.position(&net), d.piece, d.next_piece, d.s);
                self.follow.push(f);
                self.drivers.push(d);
                self.moved.push(true);
                self.wrecks.push(None);
                self.damage.push(Damage::default());
                self.builds.push(Default::default());
                out.push(self.rng.randi_range(0, colors - 1));
                self.next_id += 1;
            }
        }
        out
    }

    fn fits(&self, d: &Driver) -> bool {
        let p = d.position(&self.net);
        self.drivers.iter().all(|o| {
            let q = o.position(&self.net);
            let (x, y) = (p[0] - q[0], p[1] - q[1]);
            (x * x + y * y).sqrt() >= MIN_SPAWN_DISTANCE
        })
    }

    /// Removes car `i` (a player takes it over); frees its turn path.
    pub fn remove(&mut self, i: usize) {
        let mut d = self.drivers.remove(i);
        d.release_gate(&mut self.gate);
        self.moved.remove(i);
        self.follow.remove(i);
        self.wrecks.remove(i);
        self.damage.remove(i);
        if i < self.signals.len() {
            self.signals.remove(i);
        }
        self.builds.remove(i);
    }

    /// `VehicleTraffic.step`. `levels` per car (if one is missing: full level), `extra` further
    /// obstacles (player and guest cars).
    pub fn step(&mut self, delta: f64, levels: &[u8], extra: &[[f32; 2]], now_ms: i64) {
        let net = self.net.clone();
        let head: Vec<[f32; 2]> = self.drivers.iter().map(|d| d.heading(&net)).collect();
        let wreck: Vec<bool> = self.wrecks.iter().map(Option::is_some).collect();
        let pos = self.positions(&net);
        let scene = Scene {
            pos: &pos,
            head: &head,
            wreck: &wreck,
            parked: &self.parked,
            extra,
        };
        swerve::plan(&mut self.drivers, &scene, &net, delta);
        let pos = self.positions(&net);
        let tick = self.frame.is_multiple_of(COARSE_EVERY);
        if self.frame.is_multiple_of(SHIFT_EVERY) {
            self.shifts += self.lane_shift(&net);
        }
        let lens: Vec<f32> = self.drivers.iter().map(|d| d.length as f32).collect();
        let mut gaps = gaps(&pos, &head, &lens, extra);
        let scene = Scene {
            pos: &pos,
            head: &head,
            wreck: &wreck,
            parked: &self.parked,
            extra,
        };
        swerve::parked_gaps(&scene, &lens, &mut gaps);
        super::traffic_people::gaps(&pos, &head, &lens, &self.people, &mut gaps);
        super::lane_gaps::apply(&self.drivers, &wreck, &net, &mut gaps);
        let mut w = World {
            net: &net,
            router: &self.router,
            lights: &self.lights,
            crosswalks: &self.crosswalks,
            gate: &mut self.gate,
            rng: &mut self.rng,
            now_ms,
        };
        for (i, d) in self.drivers.iter_mut().enumerate() {
            let lvl = levels.get(i).copied().unwrap_or(FULL);
            let run = !(lvl == SLEEP || (lvl == COARSE && !tick)) && self.wrecks[i].is_none();
            self.moved[i] = run;
            if run {
                let dt = if lvl == COARSE {
                    delta * COARSE_EVERY as f64
                } else {
                    delta
                };
                d.update(dt, gaps[i] as f64, &mut w);
                self.follow[i].update(&net, d.position(&net), d.piece, d.next_piece, d.s);
            }
        }
        let blocked = super::traffic_react::extra_gaps(&pos, &head, &lens, extra);
        super::traffic_react::step(self, delta as f32, &blocked);
        self.step_wrecks(delta as f32);
        self.step_builds(delta);
        self.frame += 1;
    }

    /// Centre per car as driven, or where a wreck lies.
    pub(super) fn positions(&self, net: &LaneNet) -> Vec<[f32; 2]> {
        (self.drivers.iter().enumerate())
            .map(|(i, d)| match self.wrecks[i] {
                Some(_) => self.pose(i).at,
                None => d.position(net),
            })
            .collect()
    }

    /// `LaneShift.run`: slowed-down cars change to a free neighbouring lane.
    fn lane_shift(&mut self, net: &LaneNet) -> i64 {
        let mut busy: HashMap<i32, Vec<f32>> = HashMap::new();
        for d in &self.drivers {
            busy.entry(d.piece).or_default().push(d.s as f32);
            if d.shift_t < 1.0 && d.shift_from >= 0 {
                busy.entry(d.shift_from).or_default().push(d.s as f32);
            }
        }
        let mut started = 0;
        let mut r = Route {
            router: &self.router,
            gate: &mut self.gate,
            rng: &mut self.rng,
        };
        for (d, wreck) in self.drivers.iter_mut().zip(&self.wrecks) {
            if wreck.is_some() || !d.wants_shift(net) {
                continue;
            }
            let side = net.pieces[d.piece as usize].side;
            let ratio = net.pieces[side as usize].length as f64
                / (net.pieces[d.piece as usize].length as f64).max(0.01);
            let at = d.s * ratio;
            let free = busy.get(&side).is_none_or(|taken| {
                taken
                    .iter()
                    .all(|&o| !(o as f64 > at - SHIFT_BACK && (o as f64) < at + SHIFT_AHEAD))
            });
            if free {
                d.shift_to_side(&mut r, net);
                busy.entry(side).or_default().push(d.s as f32);
                started += 1;
            }
        }
        started
    }
}

/// Gap per car to the next other car or obstacle ahead (like `CarGapsNative`); `lens` are
/// the body lengths (an obstacle counts as one [`CAR_LENGTH`] car).
pub fn gaps(pos: &[[f32; 2]], head: &[[f32; 2]], lens: &[f32], extra: &[[f32; 2]]) -> Vec<f32> {
    use godot::builtin::Vector2;
    let v = |p: [f32; 2]| Vector2::new(p[0], p[1]);
    let (range, width, car) = (LEAD_RANGE as f32, LEAD_WIDTH as f32, CAR_LENGTH as f32);
    (0..pos.len())
        .map(|i| {
            let me = (v(pos[i]), v(head[i]));
            let cars = pos
                .iter()
                .enumerate()
                .filter(|(j, _)| *j != i)
                .map(|(j, o)| {
                    let length = 0.5 * (lens[i] + lens[j]);
                    pair_gap(i, j, me.0, me.1, v(*o), range, width, length)
                });
            let obstacle = 0.5 * (lens[i] + car);
            extra
                .iter()
                .map(|o| gap(me.0, me.1, v(*o), range, width, obstacle))
                .chain(cars)
                .fold(f32::INFINITY, f32::min)
        })
        .collect()
}
