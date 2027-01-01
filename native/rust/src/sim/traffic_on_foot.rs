//! Players on foot on the roadway. The cars brake for them as for everybody else there
//! ([`super::traffic_people`]), honk ([`super::traffic_react`]), and whoever does not go away
//! for long is driven around like a parked car as soon as there is room ([`super::swerve`]).

use super::swerve::local;
use super::traffic::TrafficSim;
use super::traffic_people::{PERSON_ROOM, PERSON_WIDTH};
use super::traffic_react::STUCK_GAP;

/// Cars wait this long (s) for somebody who stands still before driving around them; longer than
/// the patience of any driver before the first honk.
const PATIENT: f32 = 10.0;
/// A car slower than this (m/s) stands.
const STANDS: f64 = 0.5;
/// Further than this (m) from where they stood is walking.
const STEP: f32 = 1.0;
/// Every such step of somebody cars drive around takes this many seconds (s) off the wait.
const FORGET: f32 = 2.0;
/// The same player in two reports: not further apart than this (m).
const SAME: f32 = 4.0;
/// A car waits for somebody this near (m) before its bumper (the room it keeps, like
/// `STUCK_GAP` for obstacles) and this far beside its middle.
const WAITS: [f32; 2] = [PERSON_ROOM + STUCK_GAP, PERSON_WIDTH];

/// One player: where, where they came to stand, how long cars have waited there, whether cars
/// drive around.
#[derive(Clone, Copy, Debug)]
pub struct OnFoot {
    pub at: [f32; 2],
    stood: [f32; 2],
    still: f32,
    pub around: bool,
}

fn dist(a: [f32; 2], b: [f32; 2]) -> f32 {
    (a[0] - b[0]).hypot(a[1] - b[1])
}

/// Players `now` on the roadway, `dt` s after the last report `old`; a car stands before those
/// that `held` holds for.
fn follow(
    old: &[OnFoot],
    now: &[[f32; 2]],
    held: impl Fn([f32; 2]) -> bool,
    dt: f32,
) -> Vec<OnFoot> {
    now.iter()
        .map(|&at| {
            let was = (old.iter().filter(|o| dist(o.at, at) < SAME))
                .min_by(|a, b| dist(a.at, at).total_cmp(&dist(b.at, at)));
            let Some(was) = was else {
                return OnFoot {
                    at,
                    stood: at,
                    still: 0.0,
                    around: false,
                };
            };
            let walks = dist(was.stood, at) > STEP;
            let still = match walks {
                true => (was.still - FORGET).max(0.0),
                false if held(at) => (was.still + dt).min(PATIENT),
                false => was.still,
            };
            OnFoot {
                at,
                stood: if walks { at } else { was.stood },
                still,
                around: still >= PATIENT || was.around && still > 0.0,
            }
        })
        .collect()
}

/// Hands in the players on the roadway this step, after the other people there.
pub fn set(sim: &mut TrafficSim, now: &[[f32; 2]], dt: f32) {
    let held =
        |at| (0..sim.drivers.len()).any(|i| sim.drivers[i].speed < STANDS && faces(sim, i, at));
    let next = follow(&sim.parked.on_foot, now, held, dt);
    sim.parked.on_foot = next;
    sim.people.extend_from_slice(now);
}

/// Whether car `i` has a player on foot right before it.
pub fn waits(sim: &TrafficSim, i: usize) -> bool {
    (sim.parked.on_foot.iter()).any(|w| faces(sim, i, w.at))
}

/// Whether `at` is right before car `i`.
fn faces(sim: &TrafficSim, i: usize, at: [f32; 2]) -> bool {
    let d = &sim.drivers[i];
    let (ahead, side) = local(d.position(&sim.net), d.heading(&sim.net), at);
    (0.0..0.5 * d.length as f32 + WAITS[0]).contains(&ahead) && side.abs() < WAITS[1]
}

#[cfg(test)]
#[path = "traffic_on_foot_tests.rs"]
mod tests;
