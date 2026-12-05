//! Alle KI-Autos einer Stadt wie `VehicleTraffic.step` und `LaneShift`
//! (src/world/vehicles/vehicle_traffic.gd, src/world/traffic/lanes/lane_shift.gd):
//! Spawnen, Lücken, Spurwechsel und Schritt in genau der Reihenfolge der GDScript-Fassung.

use std::collections::HashMap;
use std::sync::Arc;

use super::driver::{CAR_LENGTH, Driver, LEAD_RANGE, LEAD_WIDTH, Route, World};
use super::gate::Gate;
use super::lanes::LaneNet;
use super::lights::Lights;
use super::rng::GodotRng;
use super::road::RoadGrid;
use super::router::LaneRouter;
use crate::car_gaps::gap;

pub const MIN_SPAWN_DISTANCE: f32 = 8.0;
pub const SPAWN_TRIES: usize = 40;
/// Spurwechsel nur jeden n-ten Schritt (`LaneShift.EVERY`), Abstände hinten/vorn.
pub const SHIFT_EVERY: u64 = 10;
pub const SHIFT_BACK: f64 = 10.0;
pub const SHIFT_AHEAD: f64 = 14.0;
/// `ActivityLevel`: Stufen und Takt der groben.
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
    /// Fahrbahn zum Aufstellen; leer = GDScript stellt auf.
    pub road: RoadGrid,
    /// Fahrbahn liegt so viel über der Spur (`StreetMesher.Y_OFFSET`).
    pub road_offset: f64,
    /// Ob das Auto im letzten Schritt gerechnet wurde (Pose neu setzen).
    pub moved: Vec<bool>,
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
            next_id: 0,
            frame: 0,
            shifts: 0,
        }
    }

    /// `VehicleTraffic.spawn_lanes`: bis zu `count` Autos; Rückgabe je neuem Auto der
    /// Farbindex (`VehicleParts.random_color`, `colors` Farben).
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
                self.drivers.push(d);
                self.moved.push(true);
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

    /// Entfernt Auto `i` (Spieler übernimmt es); gibt seinen Abbiegeweg frei.
    pub fn remove(&mut self, i: usize) {
        let mut d = self.drivers.remove(i);
        d.release_gate(&mut self.gate);
        self.moved.remove(i);
    }

    /// `VehicleTraffic.step`. `levels` je Auto (fehlt eins: volle Stufe), `extra` weitere
    /// Hindernisse (Spieler- und Gastautos).
    pub fn step(&mut self, delta: f64, levels: &[u8], extra: &[[f32; 2]], now_ms: i64) {
        let net = self.net.clone();
        let pos: Vec<[f32; 2]> = self.drivers.iter().map(|d| d.position(&net)).collect();
        let head: Vec<[f32; 2]> = self.drivers.iter().map(|d| d.heading(&net)).collect();
        let tick = self.frame.is_multiple_of(COARSE_EVERY);
        if self.frame.is_multiple_of(SHIFT_EVERY) {
            self.shifts += self.lane_shift(&net);
        }
        let gaps = gaps(&pos, &head, extra);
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
            let run = !(lvl == SLEEP || (lvl == COARSE && !tick));
            self.moved[i] = run;
            if run {
                let dt = if lvl == COARSE {
                    delta * COARSE_EVERY as f64
                } else {
                    delta
                };
                d.update(dt, gaps[i] as f64, &mut w);
            }
        }
        self.frame += 1;
    }

    /// `LaneShift.run`: ausgebremste Autos wechseln auf eine freie Nachbarspur.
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
        for d in self.drivers.iter_mut() {
            if !d.wants_shift(net) {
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

/// Lücke je Auto zum nächsten anderen Auto oder Hindernis vor ihm (wie `CarGapsNative`).
pub fn gaps(pos: &[[f32; 2]], head: &[[f32; 2]], extra: &[[f32; 2]]) -> Vec<f32> {
    use godot::builtin::Vector2;
    let v = |p: [f32; 2]| Vector2::new(p[0], p[1]);
    let (range, width, length) = (LEAD_RANGE as f32, LEAD_WIDTH as f32, CAR_LENGTH as f32);
    (0..pos.len())
        .map(|i| {
            let others = pos
                .iter()
                .enumerate()
                .filter(|(j, _)| *j != i)
                .map(|(_, p)| p);
            others
                .chain(extra.iter())
                .map(|o| gap(v(pos[i]), v(head[i]), v(*o), range, width, length))
                .fold(f32::INFINITY, f32::min)
        })
        .collect()
}
