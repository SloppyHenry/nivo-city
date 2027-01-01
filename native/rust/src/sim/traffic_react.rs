//! AI drivers reacting to the player ([`TrafficSim`]): a driver stuck behind the player's
//! car (or any standing obstacle) honks once their patience runs out, again now and then;
//! a car meeting the player driving the wrong way in its lane brakes, edges to the right
//! within its lane and honks. Only ever slower than the driver model wants, so minimum
//! gap and stop line hold. Going round a standing obstacle on a free neighbouring lane is
//! the lane change of [`TrafficSim`] (slowed cars change lanes).

use super::crowd_traits::unit;
use super::driver::{CAR_LENGTH, DECEL, LEAD_RANGE, LEAD_WIDTH, QUEUE_GAP};
use super::traffic::TrafficSim;
use crate::car_gaps::gap;

/// The player's car as the traffic sees it.
#[derive(Clone, Copy, Debug, Default)]
pub struct PlayerCar {
    pub at: [f32; 2],
    pub yaw: f32,
    pub vel: [f32; 2],
}

/// What a car shows right now (see [`super::traffic_signals`]).
#[derive(Clone, Copy, Debug, Default)]
pub struct Signal {
    /// Time (s) still honking, time stuck behind an obstacle, rest until honking again.
    pub honk: f32,
    pub blocked: f32,
    pub rest: f32,
    /// Hazard lights on (broken down, see the street events).
    pub hazard: bool,
    /// Blue light and siren on.
    pub siren: bool,
    /// Sideways shift (m, right positive) within the lane, for the display.
    pub nudge: f32,
}

/// An obstacle this close (m) ahead and a car this slow (m/s) means stuck behind it.
const STUCK_GAP: f32 = (QUEUE_GAP + 2.0) as f32;
const STUCK_SPEED: f64 = 0.5;
/// Patience (s) before the first honk: from, plus up to by character.
const PATIENCE: (f32, f32) = (2.0, 6.0);
/// Honk length (s) and pause until the next one (s, from, plus up to).
const HONK: (f32, f32) = (0.5, 1.2);
const AGAIN: (f32, f32) = (3.0, 4.0);
/// Wrong-way player: seen this far ahead (m), this close sideways (m), from this speed
/// (m/s); cars stop this far (m) before them and edge this far (m) to the right.
const ONCOMING_AHEAD: f32 = 45.0;
const ONCOMING_SIDE: f32 = 2.2;
const ONCOMING_SPEED: f32 = 3.0;
const ONCOMING_STOP: f64 = 9.0;
const NUDGE: f32 = 0.9;
const NUDGE_RATE: f32 = 1.2;

fn dot(a: [f32; 2], b: [f32; 2]) -> f32 {
    a[0] * b[0] + a[1] * b[1]
}

/// Whether the player comes at car `i` in its lane; distance ahead (m) if so.
fn oncoming(sim: &TrafficSim, i: usize, p: &PlayerCar) -> Option<f32> {
    let d = &sim.drivers[i];
    let (at, h) = (d.position(&sim.net), d.heading(&sim.net));
    let speed = p.vel[0].hypot(p.vel[1]);
    if speed < ONCOMING_SPEED {
        return None;
    }
    let pv = [p.vel[0] / speed, p.vel[1] / speed];
    let rel = [p.at[0] - at[0], p.at[1] - at[1]];
    let ahead = dot(rel, h);
    let side = (rel[0] * h[1] - rel[1] * h[0]).abs();
    (dot(pv, h) < -0.7 && ahead > 0.0 && ahead < ONCOMING_AHEAD && side < ONCOMING_SIDE)
        .then_some(ahead)
}

/// After the drivers' step: honking, braking and edging aside. `gaps` to the nearest
/// obstacle (`extra`) per car, `dt` the step.
pub fn step(sim: &mut TrafficSim, dt: f32, extra_gaps: &[f32]) {
    sim.signals.resize(sim.drivers.len(), Signal::default());
    sim.wrong_way = false;
    let waits: Vec<bool> = (0..sim.drivers.len())
        .map(|i| super::traffic_on_foot::waits(sim, i))
        .collect();
    for i in 0..sim.drivers.len() {
        if sim.off_lane(i) {
            continue;
        }
        let threat = sim.player.and_then(|p| oncoming(sim, i, &p));
        let id = sim.drivers[i].id;
        let s = &mut sim.signals[i];
        s.honk = (s.honk - dt).max(0.0);
        s.rest = (s.rest - dt).max(0.0);
        let goal = if threat.is_some() { NUDGE } else { 0.0 };
        s.nudge += (goal - s.nudge).clamp(-NUDGE_RATE * dt, NUDGE_RATE * dt);
        let d = &mut sim.drivers[i];
        if let Some(ahead) = threat {
            sim.wrong_way = true;
            let room = (ahead as f64 - ONCOMING_STOP).max(0.0);
            d.speed = d.speed.min((2.0 * DECEL * room).sqrt());
            if s.rest <= 0.0 {
                honk(s, id);
            }
            continue;
        }
        let behind = waits[i] || extra_gaps.get(i).is_some_and(|&g| g < STUCK_GAP);
        let stuck = behind && d.speed < STUCK_SPEED;
        s.blocked = if stuck { s.blocked + dt } else { 0.0 };
        let wait = PATIENCE.0 + PATIENCE.1 * unit(id, 40);
        if s.blocked > wait && s.rest <= 0.0 {
            honk(s, id);
        }
    }
}

fn honk(s: &mut Signal, id: i64) {
    let k = unit(id, 41 + (s.rest.to_bits() as u64 & 7));
    s.honk = HONK.0 + HONK.1 * k * (1.0 - unit(id, 40));
    s.rest = s.honk + AGAIN.0 + AGAIN.1 * k;
}

/// Gap per car to the nearest obstacle ahead only (not other cars), as in
/// [`super::traffic_gaps::gaps`].
pub fn extra_gaps(
    pos: &[[f32; 2]],
    head: &[[f32; 2]],
    lens: &[f32],
    extra: &[[f32; 2]],
) -> Vec<f32> {
    use godot::builtin::Vector2;
    let v = |p: [f32; 2]| Vector2::new(p[0], p[1]);
    let (range, width, car) = (LEAD_RANGE as f32, LEAD_WIDTH as f32, CAR_LENGTH as f32);
    (0..pos.len())
        .map(|i| {
            let obstacle = 0.5 * (lens[i] + car);
            extra
                .iter()
                .map(|o| gap(v(pos[i]), v(head[i]), v(*o), range, width, obstacle))
                .fold(f32::INFINITY, f32::min)
        })
        .collect()
}

#[cfg(test)]
#[path = "traffic_react_tests.rs"]
mod tests;
