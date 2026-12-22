//! What the crowd notices by itself ([`super::stimulus`]): someone knocked out or jumping
//! out of the way, the player's car racing close past people or driving on the sidewalk.
//! Horn, crash, engine noise and wrong-way driving come from outside (`stimulus` call).

use super::crowd::Crowd;
use super::stimulus::{Cause, Stimuli};

/// From this speed (m/s, 50 km/h) a car close to people counts as racing.
const RACING: f32 = 13.9;
/// People this close (m) to a racing car feel it.
const RACING_NEAR: f32 = 7.0;
/// Car centre this close (m) to a sidewalk line counts as on the sidewalk.
const ON_WALK: f32 = 1.6;
/// The car must move for that (m/s).
const ON_WALK_SPEED: f32 = 0.8;
/// The player's car as cause (the host's own driver; guests' cars hit nobody).
pub const PLAYER: i64 = 0;

/// Events in the street and what was seen last step.
#[derive(Default, Clone, Debug)]
pub struct Senses {
    pub stimuli: Stimuli,
    /// Hit code per person in the last step ([`super::crowd_hit::Hit::code`]).
    hit_was: Vec<u8>,
    /// Events for the game since it last asked: cause, place, person (-1 none).
    pub log: Vec<(Cause, [f32; 2], i64)>,
}

/// Distance from `p` to the segment `a`-`b`.
pub fn to_segment(p: [f32; 2], a: [f32; 2], b: [f32; 2]) -> f32 {
    let ab = [b[0] - a[0], b[1] - a[1]];
    let l2 = ab[0] * ab[0] + ab[1] * ab[1];
    let t = if l2 > 0.0 {
        (((p[0] - a[0]) * ab[0] + (p[1] - a[1]) * ab[1]) / l2).clamp(0.0, 1.0)
    } else {
        0.0
    };
    (p[0] - a[0] - ab[0] * t).hypot(p[1] - a[1] - ab[1] * t)
}

/// Whether `p` lies on a sidewalk (near a sidewalk line that is no crossing).
pub fn on_sidewalk(c: &Crowd, p: [f32; 2]) -> bool {
    let g = &c.graph;
    if c.way.active() {
        return c.way.on(g, p);
    }
    g.neighbors.iter().enumerate().any(|(a, ns)| {
        ns.iter().any(|&b| {
            (a as i32) < b
                && g.crossing_between(a as i32, b) < 0
                && to_segment(p, g.nodes[a], g.nodes[b as usize]) < ON_WALK
        })
    })
}

/// Adds what the crowd itself sees this step.
pub fn detect(c: &mut Crowd) {
    let n = c.walkers.len();
    c.senses.hit_was.resize(n, 0);
    for i in 0..n {
        let code = c.walkers[i].hit.code();
        let was = c.senses.hit_was[i];
        let at = c.walkers[i].pos;
        if code == 2 && was != 2 {
            c.senses.stimuli.add(Cause::KnockOut, at, 1.0, PLAYER);
            c.senses.log.push((Cause::KnockOut, at, c.walkers[i].id));
            super::services::down(c, i);
        } else if code == 1 && was == 0 && !c.walkers[i].hit.blame {
            c.senses.stimuli.add(Cause::NearMiss, at, 0.4, -1);
        } else if code == 1 && was == 0 {
            c.senses.stimuli.add(Cause::NearMiss, at, 0.7, PLAYER);
            c.senses.log.push((Cause::NearMiss, at, c.walkers[i].id));
        }
        c.senses.hit_was[i] = code;
    }
    let Some(car) = c.car else {
        return;
    };
    let speed = car.vel[0].hypot(car.vel[1]);
    if speed > RACING {
        let close = c
            .walkers
            .iter()
            .any(|w| !w.parked && (w.pos[0] - car.at[0]).hypot(w.pos[1] - car.at[1]) < RACING_NEAR);
        if close {
            let k = ((speed - RACING) / 10.0).clamp(0.3, 1.0);
            c.senses.stimuli.add(Cause::Speeding, car.at, k, PLAYER);
        }
    }
    if speed > ON_WALK_SPEED && on_sidewalk(c, car.at) {
        let before = c.senses.stimuli.list.len();
        c.senses.stimuli.add(Cause::OnSidewalk, car.at, 1.0, PLAYER);
        if c.senses.stimuli.list.len() > before {
            c.senses.log.push((Cause::OnSidewalk, car.at, -1));
        }
    }
}
