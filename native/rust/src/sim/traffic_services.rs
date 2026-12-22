//! Ambulance and patrol car among the AI cars: normally they cruise like everybody else; on
//! a call ([`super::services`]) they drive there by the shortest way with siren, through red
//! lights, and the cars around make way: those ahead and oncoming edge to the right and
//! slow down, the siren passes between them. Too far away they start from somewhere nearer
//! nobody sees. At the scene they stand with blue light until the call is over.

use super::driver::Route;
use super::lanes::{Kind, LaneNet};
use super::services::{AMBULANCE, POLICE, Unit};
use super::traffic::TrafficSim;

/// Which cars (by number, the same for host and guests) are ambulance and patrol car.
/// `VehicleModels.SERVICE_TYPES` gives them their looks.
pub const AMBULANCE_CAR: i64 = 7;
pub const POLICE_CAR: i64 = 11;

/// A new way once the scene has moved this far (m).
const MOVED: f32 = 12.0;
/// Arrived this near (m) to the scene as the crow flies.
const THERE: f32 = 13.0;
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
/// Faster than their usual pace.
const HASTE: f64 = 1.45;

/// Emergency run of one unit.
#[derive(Clone, Debug)]
struct Run {
    unit: u8,
    at: [f32; 2],
    /// Lane the way leads to and the place the way was planned for.
    lane: i32,
    planned: [f32; 2],
    there: bool,
    /// Seconds standing near the scene without getting through.
    stuck: f32,
}

#[derive(Default, Clone, Debug)]
pub struct Services {
    runs: Vec<Run>,
}

/// Unit of car `id`: 0 none, [`AMBULANCE`], [`POLICE`].
pub fn unit_of(id: i64) -> u8 {
    match id {
        AMBULANCE_CAR => AMBULANCE,
        POLICE_CAR => POLICE,
        _ => 0,
    }
}

fn dist(a: [f32; 2], b: [f32; 2]) -> f32 {
    (a[0] - b[0]).hypot(a[1] - b[1])
}

fn car(sim: &TrafficSim, unit: u8) -> Option<usize> {
    sim.drivers.iter().position(|d| unit_of(d.id) == unit)
}

/// Lane nearest to `at`; -1 without lanes.
fn lane_at(net: &LaneNet, at: [f32; 2]) -> i32 {
    let near = |i: usize| {
        let pts = &net.pieces[i].points;
        pts.windows(2)
            .map(|w| {
                let (a, b) = ([w[0][0], w[0][2]], [w[1][0], w[1][2]]);
                super::crowd_senses::to_segment(at, a, b)
            })
            .fold(f32::INFINITY, f32::min)
    };
    (0..net.pieces.len())
        .filter(|&i| net.pieces[i].kind == Kind::Lane)
        .map(|i| (i, near(i)))
        .min_by(|a, b| a.1.total_cmp(&b.1))
        .map_or(-1, |(i, _)| i as i32)
}

/// The open calls (unit, place); units without one go back to normal.
pub fn set_calls(sim: &mut TrafficSim, calls: &[(u8, [f32; 2])]) {
    let old = std::mem::take(&mut sim.services.runs);
    for r in &old {
        if !calls.iter().any(|c| c.0 == r.unit) {
            stand_down(sim, r.unit);
        }
    }
    let mut runs: Vec<Run> = Vec::new();
    for &(unit, at) in calls {
        if runs.iter().any(|r| r.unit == unit) || car(sim, unit).is_none() {
            continue;
        }
        let mut run = old.iter().find(|r| r.unit == unit).cloned().unwrap_or(Run {
            unit,
            at,
            lane: -1,
            planned: [f32::INFINITY; 2],
            there: false,
            stuck: 0.0,
        });
        run.at = at;
        runs.push(run);
    }
    sim.services.runs = runs;
}

fn stand_down(sim: &mut TrafficSim, unit: u8) {
    if let Some(i) = car(sim, unit) {
        let d = &mut sim.drivers[i];
        (d.siren, d.halt, d.aside) = (false, false, 0.0);
        d.factor /= HASTE;
        if let Some(s) = sim.signals.get_mut(i) {
            (s.siren, s.hazard) = (false, false);
        }
    }
}

/// Cars on their way: unit, place, arrived.
pub fn units(sim: &TrafficSim) -> Vec<Unit> {
    let at = |r: &Run| car(sim, r.unit).map(|i| (r.unit, sim.pose(i).at, r.there));
    sim.services.runs.iter().filter_map(at).collect()
}

/// Before the drivers' step: orders for the units, everybody else makes way.
pub fn step(sim: &mut TrafficSim, dt: f32) {
    if sim.services.runs.is_empty() {
        return;
    }
    for d in &mut sim.drivers {
        d.aside = 0.0;
    }
    let mut runs = std::mem::take(&mut sim.services.runs);
    for r in &mut runs {
        let Some(i) = car(sim, r.unit).filter(|&i| sim.wrecks[i].is_none()) else {
            continue;
        };
        if !sim.drivers[i].siren && !r.there {
            sim.drivers[i].factor *= HASTE;
        }
        let stands = sim.drivers[i].speed < 0.5;
        r.stuck = if stands { r.stuck + dt } else { 0.0 };
        drive(sim, r, i);
        if !r.there {
            make_way(sim, i);
        }
    }
    sim.services.runs = runs;
}

/// Leads unit car `i` to the scene of `r`, or lets it stand there.
fn drive(sim: &mut TrafficSim, r: &mut Run, i: usize) {
    let net = sim.net.clone();
    if dist(r.planned, r.at) > MOVED || r.lane < 0 {
        r.planned = r.at;
        r.lane = lane_at(&net, r.at);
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
    r.there = dist(here, r.at) < reach;
    let d = &mut sim.drivers[i];
    (d.siren, d.halt) = (true, r.there);
    sim.signals.resize(sim.drivers.len(), Default::default());
    sim.signals[i].siren = true;
    sim.signals[i].hazard = r.there; // blue light only, the siren is off at the scene
    if r.there || r.lane < 0 {
        return;
    }
    let way = sim.router.distances(r.lane);
    let d = &sim.drivers[i];
    // In the camera's view, but too far off to be made out, does not count as seen.
    let seen = d.watched && dist(here, r.at) < UNSEEN;
    let lost = way[d.piece as usize] > FAR || r.stuck > GIVE_UP.0;
    if lost && !seen {
        r.stuck = 0.0;
        start_nearer(sim, r, i, &way);
    }
    let d = &mut sim.drivers[i];
    d.goal = r.lane;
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
        let clear = |d: &super::driver::Driver| dist(d.position(&net), p) > START_ROOM;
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
    let mut passing = false;
    for j in 0..sim.drivers.len() {
        let d = &sim.drivers[j];
        if j == i || sim.wrecks[j].is_some() || d.siren {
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
        d.speed = d.speed.min(if ahead < CLOSE { STAND } else { SLOW });
    }
    if passing {
        sim.drivers[i].aside = PASS;
    }
}

#[cfg(test)]
#[path = "traffic_services_tests.rs"]
mod tests;
