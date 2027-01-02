//! A player shoves or punches people: the nearest one in front staggers away, too much of
//! it and they are out for a while ([`super::crowd_hit`]: lying, getting up, walking on;
//! nobody dies). [`strike`] takes any [`Blow`], so weapons only need another strength.
//! Afterwards the timid run off and the others shake a fist.

use super::crowd::{Crowd, State};
use super::crowd_dodge::STAGGER;
use super::crowd_hit::{Phase, chance};
use super::crowd_places::Pose;
use super::crowd_react::Act;
use super::crowd_social::{dot, norm, offset, sub};
use super::crowd_traits;

/// What hits a person.
#[derive(Clone, Copy, Debug)]
pub struct Blow {
    /// Reach (m) in front of the player.
    pub reach: f32,
    /// How far (m) the person staggers.
    pub push: f32,
    /// How much it wears them out: from, plus up to; at 1 they are knocked out.
    pub hurt: (f32, f32),
    /// Throw (m/s) of a knock-out.
    pub throw: f32,
}

pub const SHOVE: Blow = Blow {
    reach: 1.5,
    push: 1.5,
    hurt: (0.1, 0.25),
    throw: 2.2,
};
pub const PUNCH: Blow = Blow {
    reach: 1.35,
    push: 0.8,
    hurt: (0.45, 0.35),
    throw: 3.0,
};

/// Cosine of half the angle in front of the player that counts.
const FRONT: f32 = 0.35;
/// How fast people recover (1/s).
const RECOVER: f32 = 0.08;
/// How far (m) the timid run, and how long the others shake their fist (s).
const RUN_OFF: f32 = 8.0;
const ANGRY: f32 = 2.5;

/// Result for the game.
pub const MISSED: i64 = 0;
pub const STAGGERED: i64 = 1;
pub const KNOCKED_OUT: i64 = 2;

/// The player at `at` facing `dir` hits whoever stands in front.
pub fn strike(c: &mut Crowd, at: [f32; 2], dir: [f32; 2], blow: Blow) -> i64 {
    let dir = norm(dir);
    let Some(i) = in_front(c, at, dir, blow.reach) else {
        return MISSED;
    };
    let o = offset(c, i);
    let w = &c.walkers[i];
    let p = [w.pos[0] + o[0], w.pos[1] + o[1]];
    let (id, yaw) = (w.id, if w.hit.holds() { w.hit.yaw } else { w.yaw });
    let away = norm(sub(p, at));
    let push = if dot(away, away) > 0.5 { away } else { dir };
    super::crowd_visits::cancel(c, i);
    super::crowd_chat::cancel(c, i);
    let (walls, w) = (&c.walls, &mut c.walkers[i]);
    let h = &mut w.hit;
    h.hits = h.hits.wrapping_add(1);
    h.hurt += blow.hurt.0 + blow.hurt.1 * chance(id, 80 + h.hits as u64);
    h.yaw = yaw;
    h.blame = true;
    if h.hurt >= 1.0 {
        h.hurt = 0.0;
        h.floor(id, p, [push[0] * blow.throw, push[1] * blow.throw]);
        return KNOCKED_OUT;
    }
    let to = [p[0] + push[0] * blow.push, p[1] + push[1] * blow.push];
    h.jump(p, to, STAGGER, walls);
    afterwards(c, i, push);
    STAGGERED
}

/// The person nearest to `at` in front (visible, not lying).
fn in_front(c: &Crowd, at: [f32; 2], dir: [f32; 2], reach: f32) -> Option<usize> {
    (0..c.walkers.len())
        .filter_map(|i| {
            let w = &c.walkers[i];
            if w.parked
                || w.mood.rides()
                || matches!(w.hit.phase, Phase::Out(_) | Phase::Rise(_) | Phase::Water)
            {
                return None;
            }
            let o = offset(c, i);
            let rel = sub([w.pos[0] + o[0], w.pos[1] + o[1]], at);
            let d = dot(rel, rel).sqrt();
            let ahead = d < 0.3 || dot(rel, dir) > FRONT * d;
            let seen = d < reach && ahead && super::crowd_visits::pose(c, i).0 != Pose::Inside;
            seen.then_some((i, d))
        })
        .min_by(|a, b| a.1.total_cmp(&b.1))
        .map(|(i, _)| i)
}

/// What person `i` does once they stand again: run off or shake a fist.
fn afterwards(c: &mut Crowd, i: usize, push: [f32; 2]) {
    let w = &c.walkers[i];
    let brave = crowd_traits::of(w.id).patience < 0.45;
    let free = w.follow.is_none() && w.state != State::Cross;
    let (act, left) = if brave || !free {
        (Act::Shout, ANGRY)
    } else {
        let to = [w.pos[0] + push[0] * RUN_OFF, w.pos[1] + push[1] * RUN_OFF];
        super::crowd_react::run_off(c, i, to);
        (Act::Flee, ANGRY)
    };
    let r = &mut c.walkers[i].react;
    (r.act, r.left, r.face) = (act, left, [-push[0], -push[1]]);
}

/// People recover from what they took.
pub fn recover(c: &mut Crowd, dt: f32) {
    for w in &mut c.walkers {
        w.hit.hurt = (w.hit.hurt - RECOVER * dt).max(0.0);
    }
}

#[cfg(test)]
#[path = "crowd_fight_tests.rs"]
mod tests;
