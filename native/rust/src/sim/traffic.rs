//! All AI cars of a city like `VehicleTraffic.step` and `LaneShift`
//! (src/world/vehicles/vehicle_traffic.gd, src/world/traffic/lanes/lane_shift.gd):
//! spawning, gaps, lane changes and step in exactly the order of the GDScript version.

use std::collections::HashMap;
use std::sync::Arc;

use super::car_damage::Damage;
use super::driver::{Driver, Route, World};
use super::follow::Follow;
use super::gate::Gate;
use super::lanes::LaneNet;
use super::lights::Lights;
use super::rng::GodotRng;
use super::road::RoadGrid;
use super::router::LaneRouter;
use super::swerve::{self, Scene};
use super::traffic_gaps::gaps;
use super::traffic_wreck::Wreck;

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
    /// Cars standing still on purpose: breakdowns ([`super::traffic_events`]).
    pub stalls: Vec<super::traffic_events::Stall>,
    /// Ambulance and police on their way ([`super::traffic_services`]).
    pub services: super::traffic_services::Services,
    /// Vehicles of buildings with bays ([`super::station_runs`]).
    pub stations: super::station_runs::Stations,
    /// Cars players have taken over ([`super::traffic_taken`]).
    pub taken: Vec<super::traffic_taken::Taken>,
    /// Cars that stand for too long go on elsewhere ([`super::jams`]).
    pub jams: super::jams::Jams,
    /// Cars that wait for too long at a junction go next ([`super::patience`]).
    pub patience: super::patience::Patience,
    /// The last way out of a jam at a junction.
    pub way_out: super::way_out::WayOut,
    next_id: i64,
    pub(super) frame: u64,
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
            stalls: Vec::new(),
            services: Default::default(),
            stations: Default::default(),
            taken: Vec::new(),
            jams: Default::default(),
            patience: Default::default(),
            way_out: Default::default(),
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
                self.push_car(d, f);
                out.push(self.rng.randi_range(0, colors - 1));
                self.next_id += 1;
            }
        }
        out
    }

    pub(super) fn fits(&self, d: &Driver) -> bool {
        self.room_at(d.position(&self.net))
    }

    /// Whether no car is near `p` (xz).
    pub(super) fn room_at(&self, p: [f32; 2]) -> bool {
        self.drivers.iter().all(|o| {
            let q = o.position(&self.net);
            let (x, y) = (p[0] - q[0], p[1] - q[1]);
            (x * x + y * y).sqrt() >= MIN_SPAWN_DISTANCE
        })
    }

    /// `VehicleTraffic.step`. `levels` per car (if one is missing: full level), `extra` further
    /// obstacles (player and guest cars).
    pub fn step(&mut self, delta: f64, levels: &[u8], extra: &[[f32; 2]], now_ms: i64) {
        let net = self.net.clone();
        super::traffic_services::step(self, delta as f32);
        super::station_runs::step(self, delta as f32, extra);
        let head = self.headings(&net);
        let wreck: Vec<bool> = (0..self.drivers.len()).map(|i| self.off_lane(i)).collect();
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
        let mut gaps = gaps(&pos, &head, &lens, extra, |i, j| {
            let past = &self.drivers[i].past;
            (!past.is_empty() && past.contains(&self.drivers[j].id))
                || super::lane_gaps::leads_twin(&self.drivers, &wreck, &net, &pos, i, j)
        });
        let scene = Scene {
            pos: &pos,
            head: &head,
            wreck: &wreck,
            parked: &self.parked,
            extra,
        };
        swerve::parked_gaps(&scene, &lens, &mut gaps);
        super::traffic_people::gaps(&pos, &head, &lens, &self.people, &mut gaps);
        super::traffic_people::on_the_way(
            &self.drivers,
            &net,
            &pos,
            &head,
            &self.people,
            &mut gaps,
        );
        super::lane_gaps::apply(&self.drivers, &wreck, &net, &mut gaps);
        super::station_runs::gaps(self, &mut gaps);
        super::knots::step(self, &pos, &head, &gaps);
        super::patience::step(self, delta);
        super::way_out::step(self, &pos, delta);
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
            if wreck[i] && self.wrecks[i].is_none() {
                continue; // between bay and lane, already moved
            }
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
        super::traffic_events::step(self, delta as f32);
        self.step_wrecks(delta as f32);
        self.step_builds(delta);
        super::jams::step(self, delta);
        self.frame += 1;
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
        let off: Vec<bool> = (0..self.drivers.len()).map(|i| self.off_lane(i)).collect();
        let mut r = Route {
            router: &self.router,
            gate: &mut self.gate,
            rng: &mut self.rng,
        };
        for (d, off) in self.drivers.iter_mut().zip(off) {
            if off || !d.wants_shift(net) {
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
