//! Ambulance, police and fire brigade: on a call ([`super::services`],
//! [`super::traffic_fires`]) the nearest free car of a building with bays
//! ([`super::station_runs`]) leaves; a city without such buildings has one ambulance and one
//! patrol car among the AI cars, which otherwise cruise like everybody else. They drive to
//! the scene by the shortest way with siren, through red lights, and the cars around make
//! way: those ahead and oncoming edge to the right and slow down, the siren passes between
//! them. Too far away they start from somewhere nearer nobody sees. At the scene they stand
//! with blue light until the call is over.

use super::driver::Route;
use super::lanes::{Kind, LaneNet};
use super::services::{AMBULANCE, FIRE, POLICE, Unit};
use super::traffic::TrafficSim;

/// Which cars (by number, the same for host and guests) are ambulance and patrol car.
/// `VehicleModels.SERVICE_TYPES` gives them their looks.
pub const AMBULANCE_CAR: i64 = 7;
pub const POLICE_CAR: i64 = 11;

/// A new way once the scene has moved this far (m).
const MOVED: f32 = 12.0;
/// Arrived this near (m) to the scene as the crow flies.
const THERE: f32 = 13.0;
/// Or this near (m) to the spot on the road next to a scene farther off.
const NEXT_TO: f64 = 12.0;
/// Stuck in traffic for this long (s) this near (m), the crew walks the rest.
const ON_FOOT: (f32, f32) = (2.5, 32.0);
/// Stuck even longer: from farther off; beyond that it starts again somewhere else.
const GIVE_UP: (f32, f32) = (9.0, 75.0);
/// Farther than this (m) by road the car starts nearer: this far away, at least and most,
/// at least so far as the crow flies, with this much room around (m).
const FAR: f32 = 280.0;
const START: (f32, f32) = (130.0, 260.0);
const START_AIR: f32 = 100.0;
const START_ROOM: f32 = 14.0;
const UNSEEN: f32 = 160.0;
/// A car from a bay is not moved during its first seconds on the road.
const FRESH: f32 = 12.0;
/// Who makes way: this far (m) ahead of the siren, oncoming cars this far, this far beside.
const WAY_AHEAD: f32 = 42.0;
const WAY_ONCOMING: f32 = 30.0;
const WAY_BESIDE: f32 = 6.5;
/// Offsets (m) of the cars making way (right) and of the siren passing them (left), and
/// the speed (m/s) they slow down to, near and just before the siren.
const ASIDE: f32 = 1.15;
const PASS: f32 = -1.25;
const SLOW: f64 = 4.0;
const STAND: f64 = 1.0;
const CLOSE: f32 = 16.0;
/// This near (m) to a junction without lights nobody else drives in across the siren.
const AT_JUNCTION: f64 = 25.0;
/// Faster than their usual pace.
const HASTE: f64 = 1.45;

/// Emergency run of one unit.
#[derive(Clone, Debug)]
struct Run {
    unit: u8,
    /// Number of the car, and seconds it has been on the road.
    car: i64,
    road: f32,
    at: [f32; 2],
    /// Lane the way leads to, the spot on it (m) and the place the way was planned for.
    lane: i32,
    spot: f64,
    planned: [f32; 2],
    there: bool,
    /// Seconds standing near the scene without getting through.
    stuck: f32,
}

#[derive(Default, Clone, Debug)]
pub struct Services {
    runs: Vec<Run>,
    /// Calls from the street and the wrecks on fire.
    calls: Vec<(u8, [f32; 2])>,
    pub fires: Vec<super::traffic_fires::Fire>,
}

/// Unit of car `i`: 0 none, [`AMBULANCE`], [`POLICE`], [`super::services::FIRE`].
pub fn unit_of(sim: &TrafficSim, i: usize) -> u8 {
    let id = sim.drivers[i].id;
    unit_of_number(id).max(sim.stations.unit(id))
}

/// Unit of an ordinary AI car by its number.
pub fn unit_of_number(id: i64) -> u8 {
    match id {
        AMBULANCE_CAR => AMBULANCE,
        POLICE_CAR => POLICE,
        _ => 0,
    }
}

fn dist(a: [f32; 2], b: [f32; 2]) -> f32 {
    (a[0] - b[0]).hypot(a[1] - b[1])
}

fn car(sim: &TrafficSim, id: i64) -> Option<usize> {
    sim.drivers.iter().position(|d| d.id == id)
}

/// Who answers a call of `unit` at `at`: the nearest free car with a bay, else the one
/// cruising in the city.
fn answer(sim: &TrafficSim, unit: u8, at: [f32; 2]) -> Option<i64> {
    let cruising = || (sim.drivers.iter()).position(|d| unit_of_number(d.id) == unit);
    let i = super::station_runs::free_unit(sim, unit, at).or_else(cruising)?;
    Some(sim.drivers[i].id)
}

/// Lane nearest to `at` and how far along it (m) that is; -1 without lanes.
fn lane_at(net: &LaneNet, at: [f32; 2]) -> (i32, f64) {
    let near = |i: usize| {
        let (mut best, mut s) = ((f32::INFINITY, 0.0), 0.0);
        for w in net.pieces[i].points.windows(2) {
            let (a, b) = ([w[0][0], w[0][2]], [w[1][0], w[1][2]]);
            let (d, long) = (super::crowd_senses::to_segment(at, a, b), dist(a, b));
            if d < best.0 {
                let along = (at[0] - a[0]) * (b[0] - a[0]) + (at[1] - a[1]) * (b[1] - a[1]);
                best = (d, s + (along / long.max(1e-3)).clamp(0.0, long));
            }
            s += long;
        }
        best
    };
    (0..net.pieces.len())
        .filter(|&i| net.pieces[i].kind == Kind::Lane)
        .map(|i| (i, near(i)))
        .min_by(|a, b| a.1.0.total_cmp(&b.1.0))
        .map_or((-1, 0.0), |(i, (_, s))| (i as i32, s as f64))
}

/// The open calls (unit, place); units without one go back to normal.
pub fn set_calls(sim: &mut TrafficSim, calls: &[(u8, [f32; 2])]) {
    sim.services.calls = calls.to_vec();
    assign(sim);
}

/// One car for every unit that is called.
pub fn assign(sim: &mut TrafficSim) {
    let fires = sim.services.fires.iter().map(|f| (FIRE, f.at));
    let calls: Vec<(u8, [f32; 2])> = (sim.services.calls.iter().copied()).chain(fires).collect();
    let old = std::mem::take(&mut sim.services.runs);
    let mut runs: Vec<Run> = Vec::new();
    for r in old {
        let call = calls.iter().find(|c| c.0 == r.unit);
        match call.filter(|_| car(sim, r.car).is_some()) {
            Some(c) => runs.push(Run { at: c.1, ..r }),
            None => stand_down(sim, r.car),
        }
    }
    for (unit, at) in calls {
        if runs.iter().any(|r| r.unit == unit) {
            continue;
        }
        let Some(id) = answer(sim, unit, at) else {
            continue;
        };
        super::station_runs::call(sim, id);
        runs.push(Run {
            unit,
            car: id,
            road: 0.0,
            at,
            lane: -1,
            spot: 0.0,
            planned: [f32::INFINITY; 2],
            there: false,
            stuck: 0.0,
        });
    }
    if runs.is_empty() {
        // Nobody is passed any more: back to the middle of the lane.
        sim.drivers.iter_mut().for_each(|d| d.aside = 0.0);
    }
    sim.services.runs = runs;
}

fn stand_down(sim: &mut TrafficSim, id: i64) {
    if let Some(i) = car(sim, id) {
        let d = &mut sim.drivers[i];
        if d.siren {
            d.factor /= HASTE;
        }
        (d.siren, d.halt, d.aside) = (false, false, 0.0);
        if let Some(s) = sim.signals.get_mut(i) {
            (s.siren, s.hazard) = (false, false);
        }
        super::station_runs::release(sim, id);
    }
}

/// Cars on their way: unit, place, arrived.
pub fn units(sim: &TrafficSim) -> Vec<Unit> {
    let at = |r: &Run| car(sim, r.car).map(|i| (r.unit, sim.pose(i).at, r.there));
    sim.services.runs.iter().filter_map(at).collect()
}

/// Before the drivers' step: orders for the units, everybody else makes way.
pub fn step(sim: &mut TrafficSim, dt: f32) {
    super::traffic_fires::step(sim, dt);
    sim.gate.urgent.clear();
    if sim.services.runs.is_empty() {
        return;
    }
    for d in &mut sim.drivers {
        d.aside = 0.0;
    }
    let mut runs = std::mem::take(&mut sim.services.runs);
    for r in &mut runs {
        let Some(i) = car(sim, r.car).filter(|&i| sim.wrecks[i].is_none()) else {
            continue;
        };
        if !sim.drivers[i].siren {
            sim.drivers[i].factor *= HASTE;
        }
        if sim.stations.holds(r.car) {
            blue_light(sim, i, false);
            continue; // still on its way out of the bay
        }
        r.road += dt;
        let stands = sim.drivers[i].speed < 0.5;
        r.stuck = if stands { r.stuck + dt } else { 0.0 };
        drive(sim, r, i);
        if !r.there {
            make_way(sim, i);
            let d = &sim.drivers[i];
            if d.next_piece >= 0 && d.held != d.next_piece {
                let rest = sim.net.pieces[d.piece as usize].length as f64 - d.s;
                if rest < AT_JUNCTION {
                    sim.gate.urgent.push((d.next_piece, d.id));
                }
            }
        }
    }
    sim.services.runs = runs;
}

/// Leads unit car `i` to the scene of `r`, or lets it stand there.
fn drive(sim: &mut TrafficSim, r: &mut Run, i: usize) {
    let net = sim.net.clone();
    let moved = dist(r.planned, r.at) > MOVED || r.lane < 0;
    if moved {
        r.planned = r.at;
        (r.lane, r.spot) = lane_at(&net, r.at);
    }
    let here = sim.drivers[i].position(&net);
    let was = r.there;
    // Some leeway once there, so it does not creep after small moves of the scene.
    let reach = match r.stuck {
        t if t > GIVE_UP.0 => GIVE_UP.1,
        t if t > ON_FOOT.0 => ON_FOOT.1,
        _ => THERE,
    };
    let reach = if was { GIVE_UP.1 } else { reach };
    // A scene away from the road: as near as the road leads.
    let d = &sim.drivers[i];
    let beside = d.piece == r.lane && (0.0..NEXT_TO).contains(&(d.s - r.spot + NEXT_TO / 2.0));
    r.there = dist(here, r.at) < reach || beside || (was && !moved);
    sim.drivers[i].halt = r.there;
    blue_light(sim, i, r.there);
    if r.there || r.lane < 0 {
        return;
    }
    let way = sim.router.distances(r.lane);
    let d = &sim.drivers[i];
    // In the camera's view, but too far off to be made out, does not count as seen.
    // Whoever has just come out of a bay was certainly seen.
    let seen = d.watched && dist(here, r.at) < UNSEEN
        || sim.stations.dock(r.car).is_some() && r.road < FRESH;
    let lost = way[d.piece as usize] > FAR || r.stuck > GIVE_UP.0;
    if lost && !seen {
        r.stuck = 0.0;
        start_nearer(sim, r, i, &way);
    }
    lead(sim, i, r.lane);
}

/// Blue light, with the siren unless `still`.
fn blue_light(sim: &mut TrafficSim, i: usize, still: bool) {
    sim.drivers[i].siren = true;
    sim.signals.resize(sim.drivers.len(), Default::default());
    sim.signals[i].siren = true;
    sim.signals[i].hazard = still;
}

/// Car `i` takes the shortest way to `lane` at the next junction.
pub fn lead(sim: &mut TrafficSim, i: usize, lane: i32) {
    let net = sim.net.clone();
    let way = sim.router.distances(lane);
    let d = &mut sim.drivers[i];
    d.goal = lane;
    let p = &net.pieces[d.piece as usize];
    if p.kind == Kind::Lane && d.held < 0 {
        let best =
            (p.next.iter().copied()).min_by(|&a, &b| way[a as usize].total_cmp(&way[b as usize]));
        d.next_piece = best.unwrap_or(d.next_piece);
    }
}

/// Puts unit car `i` on a lane out of sight that is not too far from the scene.
fn start_nearer(sim: &mut TrafficSim, r: &Run, i: usize, way: &[f32]) {
    let net = sim.net.clone();
    let start = |k: usize| net.pieces[k].points.first().map(|p| [p[0], p[2]]);
    let free = |p: [f32; 2]| {
        let clear = |d: &super::driver::Driver| {
            sim.stations.holds(d.id) || dist(d.position(&net), p) > START_ROOM
        };
        dist(p, r.at) > START_AIR && sim.drivers.iter().all(clear)
    };
    let lanes: Vec<usize> = (0..net.pieces.len())
        .filter(|&k| net.pieces[k].kind == Kind::Lane)
        .filter(|&k| (START.0..START.1).contains(&way[k]))
        .filter(|&k| start(k).is_some_and(free))
        .collect();
    let Some(&lane) = lanes.get(sim.shifts as usize % lanes.len().max(1)) else {
        return;
    };
    let mut route = Route {
        router: &sim.router,
        gate: &mut sim.gate,
        rng: &mut sim.rng,
    };
    sim.drivers[i].enter(lane as i32, 0.0, &mut route, &net);
}

/// Cars ahead of the siren `i` and oncoming ones edge right and slow down; it passes left.
fn make_way(sim: &mut TrafficSim, i: usize) {
    let net = sim.net.clone();
    let (at, h) = (sim.drivers[i].position(&net), sim.drivers[i].heading(&net));
    // While the siren itself stands, the others clear the road as fast as they may.
    let moving = sim.drivers[i].speed > 0.5;
    let mut passing = false;
    for j in 0..sim.drivers.len() {
        let d = &sim.drivers[j];
        if j == i || sim.off_lane(j) || d.siren {
            continue;
        }
        let (p, g) = (d.position(&net), d.heading(&net));
        let rel = [p[0] - at[0], p[1] - at[1]];
        let ahead = rel[0] * h[0] + rel[1] * h[1];
        let beside = (rel[0] * h[1] - rel[1] * h[0]).abs();
        let facing = h[0] * g[0] + h[1] * g[1];
        let reach = if facing > 0.5 {
            WAY_AHEAD
        } else if facing < -0.7 {
            WAY_ONCOMING
        } else {
            continue;
        };
        if !(-6.0..reach).contains(&ahead) || beside > WAY_BESIDE {
            continue;
        }
        if net.pieces[d.piece as usize].kind != Kind::Lane {
            continue; // clears the junction first
        }
        passing |= facing > 0.5;
        let d = &mut sim.drivers[j];
        d.aside = ASIDE;
        d.speed = d
            .speed
            .min(if moving && ahead < CLOSE { STAND } else { SLOW });
    }
    if passing {
        sim.drivers[i].aside = PASS;
    }
}

#[cfg(test)]
#[path = "traffic_services_tests.rs"]
mod tests;
