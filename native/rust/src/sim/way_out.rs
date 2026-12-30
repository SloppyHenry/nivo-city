//! The last way out of a jam at a junction: a car that has been stuck on or right before one
//! for very long goes on at walking pace and drives through the other cars of the traffic until
//! it is out of the junction. One car per junction at a time, those with room behind the
//! junction first. Everything else stays an obstacle: players and their cars, people, animals,
//! parked cars, wrecks, and vehicles on a call.

use std::collections::HashMap;

use super::driver::{Driver, MIN_GAP, STUCK_SPEED};
use super::lane_gaps::half_sum;
use super::lanes::{Kind, LaneNet};
use super::lights::Light;
use super::stations::dist;
use super::traffic::TrafficSim;

/// Stuck this long (s): not got any further than `MOVED` (m) in that time.
pub const LONG: f64 = 150.0;
const MOVED: f32 = 2.0;
/// So long (s) if the lane behind the junction is full: one car more squeezes in then, as all
/// may wait for each other around a block.
const FULL: f64 = 200.0;
/// Right before a junction: the front this near (m) to the end of the lane.
const BEFORE: f64 = 6.0;
/// This near (m) to each other it is the same junction.
const SAME: f32 = 25.0;
/// Cars this near (m) are driven through.
const NEAR: f32 = 40.0;
/// Something else in its way for so long (s): the next one's turn, and it waits again.
const GIVE_UP: f64 = 20.0;
/// So long (s) nobody else goes afterwards; mostly the others get on by themselves.
const PAUSE: f64 = 5.0;
/// Slower than this (m/s) a car behind the junction does not make room.
const FLOWS: f64 = 2.0;
/// Looked for every n-th step only.
const EVERY: u64 = 10;

/// A car on its way out of the junction around `at`.
#[derive(Clone, Copy, Debug)]
struct Exit {
    id: i64,
    at: [f32; 2],
    /// Out once it has got through so many pieces; or it has been put elsewhere.
    pieces: i64,
    respawns: i64,
    stands: f64,
}

#[derive(Default, Clone, Debug)]
pub struct WayOut {
    exits: Vec<Exit>,
    /// Junctions where one has just left, and for how long (s) nobody else does.
    pauses: Vec<([f32; 2], f64)>,
    /// Per car (number) where it got stuck and how long (s) ago.
    stuck: HashMap<i64, ([f32; 2], f64)>,
    /// How often a car has been let out.
    pub used: i64,
}

impl WayOut {
    fn stuck(&self, id: i64) -> f64 {
        self.stuck.get(&id).map_or(0.0, |s| s.1)
    }

    fn count(&mut self, drivers: &[Driver], pos: &[[f32; 2]], delta: f64) {
        for (d, &p) in drivers.iter().zip(pos) {
            let s = self.stuck.entry(d.id).or_insert((p, 0.0));
            *s = match dist(s.0, p) < MOVED {
                true => (s.0, s.1 + delta),
                false => (p, 0.0),
            };
        }
        if self.stuck.len() > drivers.len() {
            self.stuck
                .retain(|id, _| drivers.iter().any(|d| d.id == *id));
        }
    }

    fn busy(&self, at: [f32; 2]) -> bool {
        let exits = self.exits.iter().map(|e| e.at);
        let mut all = exits.chain(self.pauses.iter().map(|p| p.0));
        all.any(|b| dist(b, at) < SAME)
    }
}

/// Before the drivers' step, after [`super::knots`] and [`super::patience`]; `pos`: car centres.
pub fn step(sim: &mut TrafficSim, pos: &[[f32; 2]], delta: f64) {
    let net = sim.net.clone();
    let mut w = std::mem::take(&mut sim.way_out);
    w.count(&sim.drivers, pos, delta);
    w.pauses.iter_mut().for_each(|p| p.1 -= delta);
    w.pauses.retain(|p| p.1 > 0.0);
    end(sim, &mut w, &net, delta);
    if sim.frame.is_multiple_of(EVERY) {
        for i in waiting(sim, &w, &net) {
            let at = junction(&sim.drivers[i], &net);
            if !w.busy(at) {
                w.exits.push(start(sim, i, at, &net));
                w.used += 1;
            }
        }
    }
    for e in &w.exits {
        lead_out(sim, e.id, pos);
    }
    sim.way_out = w;
}

/// Ends the way of those that are out, gone, or held up by something they must not touch.
fn end(sim: &mut TrafficSim, w: &mut WayOut, net: &LaneNet, delta: f64) {
    let mut exits = std::mem::take(&mut w.exits);
    exits.retain_mut(|e| {
        let Some(d) = sim.drivers.iter_mut().find(|d| d.id == e.id) else {
            w.pauses.push((e.at, PAUSE));
            return false;
        };
        let stands = d.speed < STUCK_SPEED;
        e.stands = if stands { e.stands + delta } else { 0.0 };
        if e.stands <= GIVE_UP && !is_out(d, e, net) {
            return true;
        }
        d.past.clear();
        sim.gate.near.retain(|id| *id != e.id);
        w.stuck.remove(&e.id);
        w.pauses.push((e.at, PAUSE));
        false
    });
    w.exits = exits;
}

fn is_out(d: &Driver, e: &Exit, net: &LaneNet) -> bool {
    let on_lane = net.pieces[d.piece as usize].kind == Kind::Lane;
    let clear = d.s >= 0.5 * d.length || d.distance_to_stop(net) < 0.5;
    d.halt || d.siren || d.respawns != e.respawns || (on_lane && d.pieces_done >= e.pieces && clear)
}

/// The path through the junction car `d` is on or right before.
fn link_of(d: &Driver, net: &LaneNet) -> Option<i32> {
    let p = &net.pieces[d.piece as usize];
    if p.kind == Kind::Link {
        return Some(d.piece);
    }
    let rest = p.length as f64 - d.s - 0.5 * d.length;
    let next = (d.next_piece >= 0 && rest < BEFORE).then_some(d.next_piece)?;
    (net.pieces[next as usize].kind == Kind::Link).then_some(next)
}

/// The middle of the junction car `d` is stuck at.
fn junction(d: &Driver, net: &LaneNet) -> [f32; 2] {
    let link = link_of(d, net).unwrap_or(d.piece) as usize;
    let c = net.point_at(link, 0.5 * net.pieces[link].length as f64);
    [c[0], c[2]]
}

/// Who may leave next, best first: with room behind the junction, already on it, stuck longest.
fn waiting(sim: &TrafficSim, w: &WayOut, net: &LaneNet) -> Vec<usize> {
    let mut out: Vec<(bool, bool, f64, i64, usize)> = Vec::new();
    for (i, d) in sim.drivers.iter().enumerate() {
        let time = w.stuck(d.id);
        if time <= LONG || d.halt || d.siren || d.speed >= FLOWS || sim.off_lane(i) {
            continue;
        }
        let Some(link) = link_of(d, net) else {
            continue;
        };
        let light = net.pieces[d.piece as usize].light;
        let before = d.piece != link;
        if before && light >= 0 && sim.lights.vehicle(light) == Light::Red {
            continue;
        }
        let exit = exit_of(d, link, net);
        let full = is_full(sim, d, exit);
        if !full || (time > FULL && !is_crammed(sim, exit)) {
            out.push((full, before, time, d.id, i));
        }
    }
    out.sort_by(|a, b| {
        ((a.0, a.1).cmp(&(b.0, b.1)))
            .then(b.2.total_cmp(&a.2))
            .then(a.3.cmp(&b.3))
    });
    out.into_iter().map(|o| o.4).collect()
}

/// The lane car `d` comes out on after the path `link`.
fn exit_of(d: &Driver, link: i32, net: &LaneNet) -> i32 {
    match d.piece == link {
        true => d.next_piece,
        false => (net.pieces[link as usize].next.first()).map_or(-1, |&n| n),
    }
}

/// Whether two cars on lane `exit` stand in each other already.
fn is_crammed(sim: &TrafficSim, exit: i32) -> bool {
    let there: Vec<&Driver> = sim.drivers.iter().filter(|d| d.piece == exit).collect();
    let inside = |a: &Driver, b: &Driver| (a.s - b.s).abs() < half_sum(a, b);
    (there.iter().enumerate()).any(|(k, a)| there[k + 1..].iter().any(|b| inside(a, b)))
}

/// Whether cars stand where `d` would come out on lane `exit`.
fn is_full(sim: &TrafficSim, d: &Driver, exit: i32) -> bool {
    let need = d.length + MIN_GAP;
    let mut there = sim.drivers.iter().filter(|o| o.piece == exit);
    there.any(|o| o.id != d.id && o.speed < FLOWS && o.s - 0.5 * o.length < need)
}

fn start(sim: &TrafficSim, i: usize, at: [f32; 2], net: &LaneNet) -> Exit {
    let d = &sim.drivers[i];
    let before = net.pieces[d.piece as usize].kind == Kind::Lane;
    Exit {
        id: d.id,
        at,
        pieces: d.pieces_done + if before { 2 } else { 1 },
        respawns: d.respawns,
        stands: 0.0,
    }
}

/// Car `id` does not see the traffic around it, and nobody drives in across its way.
fn lead_out(sim: &mut TrafficSim, id: i64, pos: &[[f32; 2]]) {
    let Some(i) = sim.drivers.iter().position(|d| d.id == id) else {
        return;
    };
    let through = |j: &usize| {
        let near = dist(pos[i], pos[*j]) < NEAR;
        near && !sim.drivers[*j].siren && !sim.off_lane(*j)
    };
    // With itself among them it keeps to walking pace even with nobody around.
    let past = (0..sim.drivers.len()).filter(through);
    let past: Vec<i64> = past.map(|j| sim.drivers[j].id).collect();
    sim.drivers[i].past = past;
    if !sim.gate.near.contains(&id) {
        sim.gate.near.push(id);
    }
    let link = link_of(&sim.drivers[i], &sim.net);
    sim.gate.turns.extend(link.map(|l| (l, id)));
}

#[cfg(test)]
#[path = "way_out_tests.rs"]
mod tests;
