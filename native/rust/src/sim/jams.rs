//! The net below the traffic: a car that stands for a long time where no player is near, or
//! where nobody looks, goes on somewhere else, far from everybody. Around each junction only
//! one at a time leaves, so that the knot comes undone without the street running empty. The
//! number of cars stays the same.

use std::collections::HashMap;

use super::driver::{Driver, Route, STUCK_SPEED};
use super::follow::Follow;
use super::lanes::LaneNet;
use super::stations::{FIRST_ID, dist};
use super::traffic::{SPAWN_TRIES, TrafficSim};

/// Standing this long (s), whatever for: longer than any red light.
const LONG: f64 = 90.0;
/// Closer than this (m) to a player no car leaves, unless it is the one with the camera, who
/// looks elsewhere; then this close.
pub const NEAR: f32 = 60.0;
const BEHIND: f32 = 40.0;
/// In the picture of the camera up to this far (m) only after standing even longer (s).
const SIGHT: f32 = 150.0;
const LATE: f64 = 120.0;
/// After one has left, the others this near (m) wait so long (s).
const AROUND: f32 = 50.0;
const PAUSE: f64 = 4.0;
/// It turns up at least this far (m) from every player, on a lane at least this long (m) where
/// nobody has been standing for so long (s).
const AWAY: f32 = 150.0;
const ROOM: f32 = 15.0;
const FLOWS: f64 = 20.0;
/// Looked for every n-th step only.
const EVERY: u64 = 10;

#[derive(Default, Clone, Debug)]
pub struct Jams {
    /// Where the player with the camera is (xz), none on a server, and all others.
    pub eye: Option<[f32; 2]>,
    pub others: Vec<[f32; 2]>,
    /// Per car (number) how long (s) it has been standing.
    still: HashMap<i64, f64>,
    /// Where one has left, and how long (s) ago.
    left: Vec<([f32; 2], f64)>,
    pub moved: i64,
}

impl Jams {
    fn standing(&self, id: i64) -> f64 {
        self.still.get(&id).copied().unwrap_or(0.0)
    }

    /// Whether some player would miss car `d` at `p`.
    fn noticed(&self, d: &Driver, p: [f32; 2]) -> bool {
        let least = match (d.watched, self.standing(d.id) > LATE) {
            (false, _) => BEHIND,
            (true, false) => SIGHT,
            (true, true) => NEAR,
        };
        self.eye.is_some_and(|e| dist(e, p) < least)
            || self.others.iter().any(|&o| dist(o, p) < least.max(NEAR))
    }

    /// Whether a player whose camera nobody knows is near enough to see a car at `p`.
    pub fn beside(&self, p: [f32; 2]) -> bool {
        self.others.iter().any(|&o| dist(o, p) < SIGHT)
    }

    fn far(&self, p: [f32; 2]) -> bool {
        (self.eye.iter().chain(&self.others)).all(|&o| dist(o, p) >= AWAY)
    }
}

/// On a server, where there is no camera: cars near a player count as seen.
pub fn watch_beside(sim: &mut TrafficSim) {
    for d in &mut sim.drivers {
        d.watched = sim.jams.beside(d.position(&sim.net));
    }
}

/// Lets the ones that have stood too long go on somewhere else.
pub fn step(sim: &mut TrafficSim, delta: f64) {
    for d in &sim.drivers {
        if d.speed < STUCK_SPEED {
            *sim.jams.still.entry(d.id).or_default() += delta;
        } else {
            sim.jams.still.remove(&d.id);
        }
    }
    sim.jams.left.iter_mut().for_each(|l| l.1 += delta);
    sim.jams.left.retain(|l| l.1 < PAUSE);
    if !sim.frame.is_multiple_of(EVERY) {
        return;
    }
    let mut stuck: Vec<usize> = (0..sim.drivers.len())
        .filter(|&i| sim.jams.standing(sim.drivers[i].id) > LONG && may_leave(sim, i))
        .collect();
    // Unseen ones first, then who has been standing longest.
    stuck.sort_by(|&a, &b| {
        let (a, b) = (&sim.drivers[a], &sim.drivers[b]);
        let long = |id: i64| sim.jams.standing(id);
        (a.watched.cmp(&b.watched))
            .then(long(b.id).total_cmp(&long(a.id)))
            .then(a.id.cmp(&b.id))
    });
    let net = sim.net.clone();
    for i in stuck {
        let p = sim.drivers[i].position(&net);
        let quiet = sim.jams.left.iter().all(|l| dist(l.0, p) >= AROUND);
        if quiet && !sim.jams.noticed(&sim.drivers[i], p) && send_away(sim, i, &net) {
            sim.jams.left.push((p, 0.0));
        }
    }
}

/// Not the cars of buildings with bays, on a call, broken down or knocked off their lane.
fn may_leave(sim: &TrafficSim, i: usize) -> bool {
    let d = &sim.drivers[i];
    let busy = d.siren || d.halt || d.id >= FIRST_ID || sim.off_lane(i);
    !busy && !sim.stalls.iter().any(|s| s.id == d.id)
}

/// Puts car `i` on a lane away from all players; false if there is no room at the moment.
fn send_away(sim: &mut TrafficSim, i: usize, net: &LaneNet) -> bool {
    for _ in 0..SPAWN_TRIES {
        let lane = sim.router.random_lane(&mut sim.rng);
        if lane < 0 || net.pieces[lane as usize].length < ROOM {
            continue;
        }
        let s = sim.rng.randf() * net.pieces[lane as usize].length as f64 * 0.5;
        let c = net.point_at(lane as usize, s);
        let flows = |sim: &TrafficSim| {
            let there = |d: &&Driver| d.piece == lane;
            (sim.drivers.iter().filter(there)).all(|d| sim.jams.standing(d.id) < FLOWS)
        };
        if !sim.jams.far([c[0], c[2]]) || !flows(sim) || !sim.room_at([c[0], c[2]]) {
            continue;
        }
        let mut r = Route {
            router: &sim.router,
            gate: &mut sim.gate,
            rng: &mut sim.rng,
        };
        let d = &mut sim.drivers[i];
        d.release_gate(r.gate);
        d.past.clear();
        (d.speed, d.stuck) = (0.0, 0.0);
        d.respawns += 1;
        d.enter(lane, s, &mut r, net);
        sim.follow[i] = Follow::default();
        let d = &sim.drivers[i];
        sim.follow[i].update(net, d.position(net), d.piece, d.next_piece, d.s);
        sim.moved[i] = true;
        sim.jams.still.remove(&sim.drivers[i].id);
        sim.jams.moved += 1;
        return true;
    }
    false
}

#[cfg(test)]
#[path = "jams_tests.rs"]
mod tests;
