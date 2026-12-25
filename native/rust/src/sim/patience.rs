//! Who has been waiting for a gap at a junction for very long goes next: cars across its way
//! get no new reservation ([`super::gate`]) until it is in. Those that have one or are too near
//! to stop gently drive on, the others know early and roll to their line. One car per junction
//! at a time, and afterwards the others flow for a while. As long as nobody waits that long,
//! nothing changes.

use super::driver::{Driver, MIN_GAP, STUCK_SPEED};
use super::lanes::{Kind, LaneNet};
use super::stations::dist;
use super::traffic::TrafficSim;

/// Waiting this long (s) for its turn.
const LONG: f64 = 60.0;
/// So long (s) the others wait for it at most, and so long they flow afterwards.
const HOLD: f64 = 12.0;
const REST: f64 = 10.0;
/// This near (m) to each other it is the same junction.
const SAME: f32 = 30.0;
/// No turn with a siren this near (m), nor into a lane where a car is slower than this (m/s)
/// before there is room for the whole car.
const SIREN: f32 = 80.0;
const FLOWS: f64 = 2.0;
/// Who would have to brake harder (m/s²) to let the car go still drives on before it.
const GENTLE: f64 = 2.0;

#[derive(Clone, Copy, Debug)]
struct Turn {
    id: i64,
    link: i32,
    at: [f32; 2],
    age: f64,
}

#[derive(Default, Clone, Debug)]
pub struct Patience {
    turns: Vec<Turn>,
    /// Junctions where the others flow again, and for how long (s) still.
    rests: Vec<([f32; 2], f64)>,
    pub given: i64,
}

/// Ends turns that are over, gives new ones and tells the gate.
pub fn step(sim: &mut TrafficSim, delta: f64) {
    let net = sim.net.clone();
    let mut p = std::mem::take(&mut sim.patience);
    p.rests.iter_mut().for_each(|r| r.1 -= delta);
    p.rests.retain(|r| r.1 > 0.0);
    p.turns.iter_mut().for_each(|t| t.age += delta);
    let done = |t: &Turn| t.age > HOLD || !waits(sim, t, &net);
    let (over, on): (Vec<Turn>, Vec<Turn>) = p.turns.iter().partition(|t| done(t));
    p.turns = on;
    p.rests.extend(over.iter().map(|t| (t.at, REST)));
    if let Some(turn) = next(sim, &p, &net) {
        p.turns.push(turn);
        let near = sim
            .drivers
            .iter()
            .filter(|d| too_near(d, &net))
            .map(|d| d.id);
        sim.gate.near.extend(near);
        p.given += 1;
    }
    sim.gate.turns = p.turns.iter().map(|t| (t.link, t.id)).collect();
    sim.gate.near.retain(|_| !p.turns.is_empty());
    sim.patience = p;
}

/// Whether the car of `t` is still in front of the junction and could drive in.
fn waits(sim: &TrafficSim, t: &Turn, net: &LaneNet) -> bool {
    let d = sim.drivers.iter().find(|d| d.id == t.id);
    d.is_some_and(|d| {
        let before = net.pieces[d.piece as usize].kind == Kind::Lane && d.next_piece == t.link;
        before && d.held != t.link && may_go(sim, d, t.at, net)
    })
}

/// The car that has been waiting longest at a junction where nobody else has a turn.
fn next(sim: &TrafficSim, p: &Patience, net: &LaneNet) -> Option<Turn> {
    let turn = |d: &Driver| {
        let c = net.point_at(d.next_piece as usize, 0.0);
        Turn {
            id: d.id,
            link: d.next_piece,
            at: [c[0], c[2]],
            age: 0.0,
        }
    };
    let taken = |at: [f32; 2]| {
        let mut busy = p
            .turns
            .iter()
            .map(|t| t.at)
            .chain(p.rests.iter().map(|r| r.0));
        busy.any(|b| dist(b, at) < SAME)
    };
    let long = |d: &&Driver| d.yields.0.is_some() && d.yields.1 > LONG && d.next_piece >= 0;
    let ready = |d: &&Driver| d.speed < STUCK_SPEED && !d.halt && !d.siren;
    (sim.drivers.iter().filter(long).filter(ready))
        .map(|d| (d, turn(d)))
        .filter(|(d, t)| !taken(t.at) && may_go(sim, d, t.at, net))
        .max_by(|(a, _), (b, _)| a.yields.1.total_cmp(&b.yields.1).then(b.id.cmp(&a.id)))
        .map(|(_, t)| t)
}

/// Whether `d` would have to brake harder than [`GENTLE`] for the line ahead.
fn too_near(d: &Driver, net: &LaneNet) -> bool {
    let on_lane = net.pieces[d.piece as usize].kind == Kind::Lane;
    let rest = d.distance_to_stop(net).max(0.0);
    on_lane && d.speed > STUCK_SPEED && d.speed * d.speed > 2.0 * GENTLE * rest
}

/// No siren around, and room for all of `d` behind the junction.
fn may_go(sim: &TrafficSim, d: &Driver, at: [f32; 2], net: &LaneNet) -> bool {
    let siren = |o: &Driver| o.siren && dist(o.position(net), at) < SIREN;
    let Some(&exit) = net.pieces[d.next_piece as usize].next.first() else {
        return true;
    };
    let need = d.length + MIN_GAP;
    let full = |o: &Driver| {
        let on = o.piece == exit && o.s - 0.5 * o.length < need;
        let coming = o.next_piece == exit && net.pieces[o.piece as usize].kind == Kind::Link;
        (on || coming) && o.speed < FLOWS
    };
    !(sim.drivers.iter()).any(|o| o.id != d.id && (siren(o) || full(o)))
}

#[cfg(test)]
#[path = "patience_tests.rs"]
mod tests;
