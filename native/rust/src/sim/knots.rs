//! Cars that wait for each other in a ring: each stands behind the next one, or waits for its
//! turn at a junction, and the last one waits for the first, so none would ever go on. After a moment one of them drives past the
//! others, slowly; they stay where they are until it is gone. [`super::turns`] keeps the
//! usual case (two oncoming turns) from coming up at all.

use super::driver::{Driver, LEAD_RANGE, LEAD_WIDTH};
use super::lane_gaps::{half_sum, leaders};
use super::lanes::{Kind, LaneNet};
use super::swerve::local;
use super::traffic::TrafficSim;

/// Standing this long (s) behind each other before one goes.
const PATIENCE: f64 = 4.0;
/// Looked for every n-th step only.
const EVERY: u64 = 10;
/// Speed (m/s) while driving past the others.
pub const CREEP: f64 = 2.5;
/// Further off than this (m) the others no longer matter.
const AWAY: f32 = 14.0;

/// Finds rings and lets one car of each go; `gaps` are the final ones of this step.
pub fn step(sim: &mut TrafficSim, pos: &[[f32; 2]], head: &[[f32; 2]], gaps: &[f32]) {
    for i in 0..sim.drivers.len() {
        if !sim.drivers[i].past.is_empty() {
            forget(&mut sim.drivers, i, pos, head);
        }
    }
    if !sim.frame.is_multiple_of(EVERY) {
        return;
    }
    let waits = |d: &Driver| d.stuck.max(d.yields.1) > PATIENCE && d.past.is_empty();
    if sim.drivers.iter().filter(|d| waits(d)).count() < 2 {
        return;
    }
    let off: Vec<bool> = (0..sim.drivers.len()).map(|i| sim.off_lane(i)).collect();
    let route = leaders(&sim.drivers, &off, &sim.net);
    let next: Vec<Option<usize>> = (0..sim.drivers.len())
        .map(|i| {
            let mine = !off[i] && waits(&sim.drivers[i]);
            if let Some(id) = sim.drivers[i].yields.0.filter(|_| mine) {
                return sim.drivers.iter().position(|d| d.id == id);
            }
            let (gap, j) = mine.then(|| ahead(&sim.drivers, i, pos, head, route[i]))??;
            (gap <= gaps[i] as f64 + 0.05 && !off[j]).then_some(j)
        })
        .collect();
    for ring in rings(&next) {
        let Some(&first) = ring.iter().min_by(|&&a, &&b| order(sim, a, b)) else {
            continue;
        };
        let ids = ring.iter().filter(|&&j| j != first);
        sim.drivers[first].past = ids.map(|&j| sim.drivers[j].id).collect();
    }
}

/// Sirens first, then who only waits for its turn (nobody is right ahead of it), then
/// whoever is out of the junction soonest.
fn order(sim: &TrafficSim, a: usize, b: usize) -> std::cmp::Ordering {
    let key = |i: usize| {
        let d = &sim.drivers[i];
        let rest = rest_in_junction(d, &sim.net);
        ((!d.siren, d.yields.0.is_none()), rest, d.id)
    };
    let (x, y) = (key(a), key(b));
    (x.0.cmp(&y.0))
        .then(x.1.total_cmp(&y.1))
        .then(x.2.cmp(&y.2))
}

fn rest_in_junction(d: &Driver, net: &LaneNet) -> f64 {
    let p = &net.pieces[d.piece as usize];
    match p.kind {
        Kind::Link => p.length as f64 - d.s,
        Kind::Lane => f64::INFINITY,
    }
}

/// The car right ahead of `i` and the gap to it: in sight or on its route.
fn ahead(
    drivers: &[Driver],
    i: usize,
    pos: &[[f32; 2]],
    head: &[[f32; 2]],
    route: Option<(f64, usize)>,
) -> Option<(f64, usize)> {
    let seen = (0..drivers.len()).filter(|&j| j != i).filter_map(|j| {
        let (ahead, side) = local(pos[i], head[i], pos[j]);
        let inside = ahead > 0.0 && ahead <= LEAD_RANGE as f32 && side.abs() <= LEAD_WIDTH as f32;
        inside.then(|| (ahead as f64 - half_sum(&drivers[i], &drivers[j]), j))
    });
    seen.chain(route).min_by(|a, b| a.0.total_cmp(&b.0))
}

/// The rings in `next` (who waits behind whom), each once.
fn rings(next: &[Option<usize>]) -> Vec<Vec<usize>> {
    let mut seen = vec![usize::MAX; next.len()];
    let mut out = Vec::new();
    for start in 0..next.len() {
        let (mut way, mut at) = (Vec::new(), Some(start));
        while let Some(i) = at.filter(|&i| seen[i] == usize::MAX) {
            seen[i] = start;
            way.push(i);
            at = next[i];
        }
        if let Some(k) = at.and_then(|i| way.iter().position(|&w| w == i)) {
            out.push(way.split_off(k));
        }
    }
    out
}

/// Cars passed or gone count again.
fn forget(drivers: &mut [Driver], i: usize, pos: &[[f32; 2]], head: &[[f32; 2]]) {
    let keep = |id: &i64| {
        let Some(j) = drivers.iter().position(|d| d.id == *id) else {
            return false;
        };
        let (ahead, side) = local(pos[i], head[i], pos[j]);
        let clear = 0.5 * half_sum(&drivers[i], &drivers[j]) as f32;
        ahead > -clear && ahead.hypot(side) < AWAY
    };
    let left: Vec<i64> = drivers[i].past.iter().copied().filter(keep).collect();
    drivers[i].past = left;
}

#[cfg(test)]
#[path = "knots_tests.rs"]
mod tests;
