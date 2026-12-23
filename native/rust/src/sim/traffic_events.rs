//! Breakdowns and quarrels for the traffic ([`TrafficSim`], planned by
//! [`super::street_events`]): the nearest car stands still with hazard lights on until the
//! event is over; the cars behind go round it on a free lane (slowed cars change lanes) or
//! wait.

use super::lanes::Kind;
use super::traffic::TrafficSim;
use super::traffic_services::unit_of;

/// A car further than this (m) from the event place is not the one.
const PICK_RANGE: f32 = 25.0;
/// Not this close (m) to the end of its lane, so the junction stays free.
const FREE_END: f64 = 8.0;
/// The event over at a place means the stalled car this near (m).
const SAME: f32 = 10.0;

/// A car standing still on purpose: driver id and seconds left.
#[derive(Clone, Copy, Debug)]
pub struct Stall {
    pub id: i64,
    pub left: f32,
}

fn far(sim: &TrafficSim, i: usize, at: [f32; 2]) -> f32 {
    let p = sim.drivers[i].position(&sim.net);
    (p[0] - at[0]).hypot(p[1] - at[1])
}

/// Whether car `i` may break down where it is.
fn fits(sim: &TrafficSim, i: usize) -> bool {
    let d = &sim.drivers[i];
    let p = &sim.net.pieces[d.piece as usize];
    sim.wrecks.get(i).is_none_or(|w| w.is_none())
        && !sim.stalls.iter().any(|s| s.id == d.id)
        && unit_of(sim, i) == 0
        && sim.stations.dock(d.id).is_none()
        && p.kind == Kind::Lane
        && p.length as f64 - d.s > FREE_END
}

/// The nearest free car to `at` stands still for `left` seconds; where it stands, or `None`
/// if none is near.
pub fn start(sim: &mut TrafficSim, at: [f32; 2], left: f32) -> Option<[f32; 2]> {
    let (i, _) = (0..sim.drivers.len())
        .filter(|&i| fits(sim, i))
        .map(|i| (i, far(sim, i, at)))
        .filter(|&(_, d)| d < PICK_RANGE)
        .min_by(|a, b| a.1.total_cmp(&b.1))?;
    let id = sim.drivers[i].id;
    sim.stalls.push(Stall { id, left });
    Some(sim.drivers[i].position(&sim.net))
}

/// The stalled car at `at` drives on.
pub fn end(sim: &mut TrafficSim, at: [f32; 2]) {
    for i in 0..sim.drivers.len() {
        if far(sim, i, at) < SAME {
            let id = sim.drivers[i].id;
            let mine = sim.stalls.iter_mut().filter(|s| s.id == id);
            mine.for_each(|s| s.left = 0.0);
        }
    }
}

/// After the drivers' step: stalled cars stand with hazard lights, finished ones go on.
pub fn step(sim: &mut TrafficSim, dt: f32) {
    sim.stalls.iter_mut().for_each(|s| s.left -= dt);
    sim.stalls.retain(|s| s.left > 0.0);
    for i in 0..sim.drivers.len() {
        let id = sim.drivers[i].id;
        if unit_of(sim, i) != 0 || sim.stations.dock(id).is_some() {
            continue; // stands and drives by its orders
        }
        let stalled = sim.stalls.iter().any(|s| s.id == id);
        if let Some(sig) = sim.signals.get_mut(i) {
            sig.hazard = stalled;
        }
        sim.drivers[i].halt = stalled;
    }
}

#[cfg(test)]
#[path = "traffic_events_tests.rs"]
mod tests;
