//! Vehicles of the bays ([`super::stations`]): they stand in their bay, leave through the
//! gate when a call comes in ([`super::traffic_services`] leads them on the road), drive back
//! afterwards and park in reverse. Traffic behind waits while one of them comes out or backs
//! in. In between they are ordinary cars on their lanes.

use super::car_damage::Damage;
use super::driver::{Driver, MIN_GAP, Route};
use super::follow::Follow;
use super::stations::{Bay, FIRST_ID, MAX_BAYS, Way};
use super::swerve::local;
use super::traffic::TrafficSim;

/// The gate goes up this long (s) before the car moves; crew on board.
pub const GATE_TIME: f32 = 2.6;
/// Speed (m/s) out of the bay and backwards into it, and how quickly it is reached (m/s²).
const OUT: f32 = 5.0;
const BACK: f32 = 1.9;
const ACCEL: f32 = 1.8;
/// A car waits this long (s) at most for the traffic before it goes all the same.
const PATIENCE: f32 = 12.0;
/// Following cars leave a returning one its space from this far (m) before its bay.
const ANNOUNCE: f64 = 45.0;
/// Stopped this near (m) to the end of its way it starts backing in.
const STOPPED: f64 = 1.6;
/// Not home after this long (s) and out of sight: it stands in its bay again.
const LOST: f32 = 180.0;
/// Room (m) to people and foreign cars ahead of the bumper on the way.
const LOOK: f32 = 2.5;
const SIDE: f32 = 1.5;
/// Steps after which a parked car is placed again.
const REFRESH: u64 = 32;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Phase {
    Parked,
    /// Called: the gate goes up; seconds so far.
    Alarm(f32),
    Out,
    /// On its lanes for a call.
    Away,
    /// On its lanes on the way back; seconds so far.
    Home(f32),
    Back,
}

/// The car of one bay (number [`FIRST_ID`] + index of the bay).
#[derive(Clone, Debug)]
pub struct Dock {
    pub id: i64,
    pub bay: usize,
    pub phase: Phase,
    /// Way driven (m), speed (m/s) and time waited (s).
    pub u: f32,
    pub v: f32,
    waited: f32,
}

#[derive(Clone, Debug, Default)]
pub struct Stations {
    pub bays: Vec<Bay>,
    pub docks: Vec<Dock>,
}

impl Stations {
    pub fn dock(&self, id: i64) -> Option<&Dock> {
        // Most cars have no bay.
        (id >= FIRST_ID)
            .then(|| self.docks.iter().find(|k| k.id == id))
            .flatten()
    }

    /// Whether car `id` is on its way between bay and lane or stands in its bay.
    pub fn holds(&self, id: i64) -> bool {
        self.dock(id)
            .is_some_and(|k| !matches!(k.phase, Phase::Away | Phase::Home(_)))
    }

    /// Whether car `id` drives backwards into its bay.
    pub fn backing(&self, id: i64) -> bool {
        self.dock(id).is_some_and(|k| k.phase == Phase::Back)
    }

    /// Unit of car `id`, 0 none.
    pub fn unit(&self, id: i64) -> u8 {
        self.dock(id).map_or(0, |k| self.bays[k.bay].unit)
    }

    pub fn way(&self, k: &Dock) -> Option<&Way> {
        self.bays[k.bay].way.as_ref()
    }
}

/// Takes over `bays` and puts a car into each that has a vehicle and none yet; returns
/// their numbers in the order of the new cars.
pub fn settle(sim: &mut TrafficSim, bays: Vec<Bay>) -> Vec<i64> {
    sim.stations.bays = bays;
    if sim.net.pieces.is_empty() {
        return Vec::new();
    }
    let mut out = Vec::new();
    for b in 0..sim.stations.bays.len().min(MAX_BAYS) {
        let bay = &sim.stations.bays[b];
        let id = FIRST_ID + b as i64;
        if bay.rule.vehicle.is_empty() || sim.stations.dock(id).is_some() {
            continue;
        }
        park(sim, b);
        out.push(id);
    }
    out
}

/// Puts the car of bay `b` into it as the last one of the traffic; it must not be there yet.
pub fn park(sim: &mut TrafficSim, b: usize) {
    let bay = &sim.stations.bays[b];
    let id = FIRST_ID + b as i64;
    let mut d = Driver::idle(id);
    d.factor = super::crowd_traits::driver(id).desire;
    d.length = super::stations::length_of(&bay.rule.vehicle);
    if let Some(w) = &bay.way {
        (d.piece, d.s) = (w.lane, w.join);
    }
    sim.push_car(d, Follow::default());
    sim.stations.docks.retain(|k| k.id != id);
    sim.stations.docks.push(Dock {
        id,
        bay: b,
        phase: Phase::Parked,
        u: 0.0,
        v: 0.0,
        waited: 0.0,
    });
    let i = sim.drivers.len() - 1;
    show(sim, i, sim.stations.docks.len() - 1);
}

/// Nearest car of `unit` to `at` that is free to go (index into the drivers).
pub fn free_unit(sim: &TrafficSim, unit: u8, at: [f32; 2]) -> Option<usize> {
    let st = &sim.stations;
    let free = |k: &&Dock| {
        st.bays[k.bay].unit == unit
            && st.bays[k.bay].way.is_some()
            && matches!(k.phase, Phase::Parked | Phase::Back | Phase::Home(_))
    };
    (st.docks.iter().filter(free))
        .filter_map(|k| Some((k, sim.drivers.iter().position(|d| d.id == k.id)?)))
        .filter(|&(_, i)| sim.wrecks[i].is_none())
        .map(|(k, i)| (super::stations::dist(st.bays[k.bay].at, at), i))
        .min_by(|a, b| a.0.total_cmp(&b.0))
        .map(|(_, i)| i)
}

fn index(sim: &TrafficSim, id: i64) -> Option<usize> {
    sim.stations.docks.iter().position(|k| k.id == id)
}

/// A call came in for car `id`.
pub fn call(sim: &mut TrafficSim, id: i64) {
    if let Some(k) = index(sim, id) {
        let k = &mut sim.stations.docks[k];
        k.waited = 0.0;
        k.phase = match k.phase {
            Phase::Parked => Phase::Alarm(0.0),
            Phase::Back => Phase::Out,
            Phase::Home(_) => Phase::Away,
            p => p,
        };
    }
}

/// The call of car `id` is over.
pub fn release(sim: &mut TrafficSim, id: i64) {
    if let Some(k) = index(sim, id) {
        let k = &mut sim.stations.docks[k];
        k.waited = 0.0;
        k.phase = match k.phase {
            Phase::Alarm(_) => Phase::Parked,
            Phase::Out => Phase::Back,
            Phase::Away => Phase::Home(0.0),
            p => p,
        };
    }
}

/// Before the drivers' step: moves the cars between bay and lane and leads the returning
/// ones home. `extra`: player and guest cars.
pub fn step(sim: &mut TrafficSim, dt: f32, extra: &[[f32; 2]]) {
    for k in 0..sim.stations.docks.len() {
        let id = sim.stations.docks[k].id;
        let Some(i) = sim.drivers.iter().position(|d| d.id == id) else {
            continue; // a player took it
        };
        if sim.wrecks[i].is_some() {
            continue;
        }
        match sim.stations.docks[k].phase {
            // Now and then, for whoever has changed its place meanwhile (a taken over city).
            Phase::Parked => sim.moved[i] = sim.frame.is_multiple_of(REFRESH),
            Phase::Away => {}
            Phase::Alarm(t) => {
                sim.moved[i] = false;
                let open = t + dt > GATE_TIME;
                let k = &mut sim.stations.docks[k];
                k.phase = if open {
                    Phase::Out
                } else {
                    Phase::Alarm(t + dt)
                };
            }
            Phase::Out | Phase::Back => drive(sim, i, k, dt, extra),
            Phase::Home(t) => home(sim, i, k, t + dt),
        }
    }
}

/// One step on the way between bay and lane.
fn drive(sim: &mut TrafficSim, i: usize, k: usize, dt: f32, extra: &[[f32; 2]]) {
    let dock = &sim.stations.docks[k];
    let Some(way) = sim.stations.way(dock) else {
        return;
    };
    let (length, gate) = (way.length(), way.gate);
    let leaving = dock.phase == Phase::Out;
    // The space is asked for once: at the gate going out, before the first metre going in.
    let at_edge = if leaving {
        (gate - 1.0..gate + 0.5).contains(&dock.u)
    } else {
        dock.u > length - STOPPED as f32 - 0.5
    };
    let hold = (at_edge && dock.waited < PATIENCE && !clear(sim, i, way))
        || blocked(sim, i, leaving, extra);
    let rest = if leaving { length - dock.u } else { dock.u };
    let top = if leaving { OUT } else { BACK };
    // Leaving it rolls onto the lane, parking it comes to a stop.
    let brake = if leaving {
        f32::INFINITY
    } else {
        (2.0 * 0.8 * rest).sqrt().max(0.15)
    };
    let dock = &mut sim.stations.docks[k];
    dock.waited = if hold { dock.waited + dt } else { dock.waited };
    dock.v = if hold {
        (dock.v - 3.0 * ACCEL * dt).max(0.0)
    } else {
        (dock.v + ACCEL * dt).min(top).min(brake)
    };
    let go = (dock.v * dt).min(rest);
    dock.u += if leaving { go } else { -go };
    let done = rest - go < 0.02;
    show(sim, i, k);
    if done && leaving {
        onto_lane(sim, i, k);
    } else if done {
        let dock = &mut sim.stations.docks[k];
        (dock.phase, dock.u, dock.v) = (Phase::Parked, 0.0, 0.0);
        sim.damage[i] = Damage::default();
        show(sim, i, k);
    }
}

/// From here on it drives like every other car.
fn onto_lane(sim: &mut TrafficSim, i: usize, k: usize) {
    let net = sim.net.clone();
    let dock = &mut sim.stations.docks[k];
    dock.phase = Phase::Away;
    let speed = dock.v as f64;
    let Some((lane, join)) = sim.stations.bays[sim.stations.docks[k].bay]
        .way
        .as_ref()
        .map(|w| (w.lane, w.join))
    else {
        return;
    };
    let mut r = Route {
        router: &sim.router,
        gate: &mut sim.gate,
        rng: &mut sim.rng,
    };
    let d = &mut sim.drivers[i];
    d.enter(lane, join, &mut r, &net);
    (d.speed, d.nudge, d.nudge_v, d.stuck) = (speed, 0.0, 0.0, 0.0);
}

/// Leads car `i` back to its bay; once it has stopped beside it, it backs in.
fn home(sim: &mut TrafficSim, i: usize, k: usize, t: f32) {
    sim.stations.docks[k].phase = Phase::Home(t);
    let dock = &sim.stations.docks[k];
    let Some((lane, join, length)) = (sim.stations.way(dock)).map(|w| (w.lane, w.join, w.length()))
    else {
        return;
    };
    let d = &sim.drivers[i];
    let rest = join - d.s;
    let there = d.piece == lane && (-0.5..STOPPED).contains(&rest) && d.speed < 0.4;
    let lost = t > LOST && !d.watched;
    if there || lost {
        sim.drivers[i].release_gate(&mut sim.gate);
        let d = &mut sim.drivers[i];
        (d.piece, d.s, d.next_piece, d.speed) = (lane, join, -1, 0.0);
        (d.nudge, d.nudge_v, d.shift_t, d.ghost) = (0.0, 0.0, 1.0, false);
        let dock = &mut sim.stations.docks[k];
        (dock.v, dock.waited) = (0.0, 0.0);
        dock.phase = if lost { Phase::Parked } else { Phase::Back };
        dock.u = if lost {
            0.0
        } else {
            (length - rest as f32).min(length)
        };
        show(sim, i, k);
        return;
    }
    super::traffic_services::lead(sim, i, lane);
}

/// No foreign car in the space the way sweeps on its lane.
fn clear(sim: &TrafficSim, i: usize, way: &Way) -> bool {
    let own = sim.drivers[i].length;
    let (from, to) = (way.from, way.join + 0.5 * own);
    sim.drivers.iter().enumerate().all(|(j, d)| {
        let half = 0.5 * d.length;
        j == i
            || d.piece != way.lane
            || sim.stations.holds(d.id)
            || d.s - half > to
            || d.s + half < from
    })
}

/// Somebody stands or walks right in front of the moving end of the car.
fn blocked(sim: &TrafficSim, i: usize, forwards: bool, extra: &[[f32; 2]]) -> bool {
    let f = &sim.follow[i];
    let (c, mut h) = (f.center(), f.heading());
    if !forwards {
        h = [-h[0], -h[1]];
    }
    let half = 0.5 * sim.drivers[i].length as f32;
    sim.people.iter().chain(extra).any(|&p| {
        let (ahead, side) = local(c, h, p);
        (half - 0.5..half + LOOK).contains(&ahead) && side.abs() < SIDE
    })
}

/// Cars on the lane keep out of the space of a car coming out or backing in, and a returning
/// car stops beside its bay.
pub fn gaps(sim: &TrafficSim, gaps: &mut [f32]) {
    for k in &sim.stations.docks {
        let Some(way) = sim.stations.way(k) else {
            continue;
        };
        let mine = sim.drivers.iter().position(|d| d.id == k.id);
        let Some(i) = mine.filter(|&i| sim.wrecks[i].is_none()) else {
            continue;
        };
        let me = &sim.drivers[i];
        let limit = match k.phase {
            Phase::Out | Phase::Back => f64::INFINITY,
            Phase::Alarm(t) if t > 0.4 * GATE_TIME => f64::INFINITY,
            Phase::Home(_) => {
                let Some(rest) = ahead_on(sim, me, way.lane, way.join) else {
                    continue;
                };
                gaps[i] = gaps[i].min((rest + MIN_GAP - 0.4) as f32);
                if me.piece != way.lane || rest > ANNOUNCE {
                    continue;
                }
                me.s
            }
            _ => continue,
        };
        for (j, d) in sim.drivers.iter().enumerate() {
            if j == i || sim.stations.holds(d.id) || (d.piece == way.lane && d.s >= limit) {
                continue;
            }
            let half = 0.5 * d.length;
            // Whoever is already in there drives on.
            if let Some(rest) = ahead_on(sim, d, way.lane, way.from - half).filter(|r| *r > -0.5) {
                gaps[j] = gaps[j].min((rest + 0.5) as f32);
            }
        }
    }
}

/// Metres car `d` has to go to arc length `s` of `lane`, on it or on its next piece.
fn ahead_on(sim: &TrafficSim, d: &Driver, lane: i32, s: f64) -> Option<f64> {
    if d.piece == lane {
        return (d.s <= s + 0.5).then_some(s - d.s);
    }
    let p = &sim.net.pieces[d.piece as usize];
    (d.next_piece == lane).then_some(p.length as f64 - d.s + s)
}

/// Shows car `i` where its dock `k` says.
fn show(sim: &mut TrafficSim, i: usize, k: usize) {
    let dock = &sim.stations.docks[k];
    let bay = &sim.stations.bays[dock.bay];
    sim.follow[i] = match &bay.way {
        Some(w) => {
            let here = w.at(dock.u);
            Follow::between(here.front, here.rear, w.at(dock.u + 0.5).front)
        }
        None => Follow::standing(bay.at, bay.out),
    };
    let v = dock.v as f64;
    sim.drivers[i].speed = v;
    sim.drivers[i].braking = v < 0.1;
    sim.moved[i] = true;
}

/// Height (m) a car between bay and lane stands on where there is no road surface; `None`
/// for cars on their lanes.
pub fn floor(sim: &TrafficSim, i: usize) -> Option<f64> {
    let id = sim.drivers[i].id;
    let k = sim.stations.dock(id).filter(|_| sim.stations.holds(id))?;
    let bay = &sim.stations.bays[k.bay];
    let Some(w) = &bay.way else {
        return Some(bay.floor as f64);
    };
    let road = sim.drivers[i].height(&sim.net) as f64 + sim.road_offset;
    let t = ((k.u - w.gate) / (w.length() * 0.6 - w.gate).max(1.0)).clamp(0.0, 1.0) as f64;
    Some(bay.floor as f64 + (road - bay.floor as f64) * t)
}

#[cfg(test)]
#[path = "station_runs_tests.rs"]
pub(super) mod tests;
