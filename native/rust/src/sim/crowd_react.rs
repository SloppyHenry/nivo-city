//! How people react to what happens in the street ([`super::stimulus`]), by character and
//! distance: turn the head and walk on, stop and gawk in a loose half circle (a few, for a
//! while), film it with the phone, shake a fist after a near miss, jump and run off from a
//! car coming at them, and the dog barks. Hurried people only look and walk on.
//! Standing around uses the stand-aside of [`super::crowd_chat`].

use super::crowd::{Crowd, State};
use super::crowd_chat::{self, Kind, Phase, Stop};
use super::crowd_places::Pose;
use super::crowd_traits;
use super::stimulus::{Cause, Stimulus};

/// What a person shows right now (codes as `CitizenReact` in GDScript).
#[derive(Clone, Copy, PartialEq, Eq, Debug, Default)]
pub enum Act {
    #[default]
    None = 0,
    Look = 1,
    Gawk = 2,
    Film = 3,
    Shout = 4,
    Flee = 5,
    Startle = 6,
    /// Plays an instrument (busker).
    Play = 7,
    /// Waves for help or a ride.
    Hail = 14,
    /// Walks unsteadily ([`super::crowd_night`]).
    Drunk = 15,
    /// Smokes in front of a pub ([`super::crowd_night`]).
    Smoke = 16,
}

#[derive(Clone, Copy, Debug, Default)]
pub struct React {
    pub act: Act,
    /// Time (s) still to show it (gawking and fleeing end with the stand-aside).
    pub left: f32,
    /// Direction to what they look at.
    pub face: [f32; 2],
    /// Last event reacted to (once per event).
    pub seen: u32,
}

/// At most this many people gawk at one event.
pub const GAWK_MAX: usize = 8;
/// Gawkers keep this distance (m) to the scene, plus up to [`GAWK_SPREAD`].
pub const GAWK_RING: f32 = 3.5;
const GAWK_SPREAD: f32 = 1.5;
/// People farther than this (m) only look.
const GAWK_FROM: f32 = 18.0;
/// Gawking time (s): from, plus up to by patience; after the event ends at most this long.
const GAWK_TIME: (f32, f32) = (6.0, 12.0);
const GAWK_AFTER: f32 = 2.0;
/// Danger this close (m) makes people run off.
const FLEE_NEAR: f32 = 6.0;
/// How far (m) they run, and how long the head stays turned or the fist up (s).
const FLEE_RUN: f32 = 6.0;
const LOOK_TIME: f32 = 2.5;
const SHOUT_TIME: f32 = 2.2;

fn dir(from: [f32; 2], to: [f32; 2]) -> [f32; 2] {
    let d = [to[0] - from[0], to[1] - from[1]];
    let l = d[0].hypot(d[1]);
    if l < 1e-4 {
        [0.0, 1.0]
    } else {
        [d[0] / l, d[1] / l]
    }
}

/// Number of people gawking at event `id` (also those walking up).
pub fn gawkers(c: &Crowd, id: u32) -> usize {
    c.walkers
        .iter()
        .filter(|w| matches!(w.react.act, Act::Gawk | Act::Film) && w.react.seen == id)
        .count()
}

/// Whether person `i` can react at all (sees it, is free to move).
fn can_react(c: &Crowd, i: usize) -> bool {
    let w = &c.walkers[i];
    !w.parked
        && w.mood.free()
        && !w.hit.holds()
        && super::crowd_visits::pose(c, i).0 != Pose::Inside
}

/// Person `i` notices event `s`.
pub fn notice(c: &mut Crowd, i: usize, s: &Stimulus) {
    let w = &c.walkers[i];
    let d = (w.pos[0] - s.at[0]).hypot(w.pos[1] - s.at[1]);
    if w.react.seen == s.id || d > s.radius() || !can_react(c, i) {
        return;
    }
    let t = crowd_traits::of(w.id);
    let u = crowd_traits::unit(w.id, 1000 + s.id as u64);
    let face = dir(w.pos, s.at);
    c.walkers[i].react.seen = s.id;
    bark(c, i, s, u);
    let leader = c.walkers[i].follow.is_none();
    let free = leader && c.walkers[i].stop.is_none() && c.walkers[i].state != State::Cross;
    let act = if s.cause.danger() && d < FLEE_NEAR && free && s.cause != Cause::Speeding {
        if u < 0.75 { Act::Flee } else { Act::Startle }
    } else if s.cause.danger() && t.patience < 0.4 && s.source >= 0 {
        Act::Shout
    } else if s.cause.scene()
        && free
        && !t.hurried()
        && d < GAWK_FROM
        && c.walkers[i].visit.is_none()
        && gawkers(c, s.id) < GAWK_MAX
        && u < 0.3 + 0.45 * t.social
    {
        if crowd_traits::unit(w_id(c, i), 77) < 0.35 {
            Act::Film
        } else {
            Act::Gawk
        }
    } else if s.cause == Cause::Loud && t.patience < 0.25 && u < 0.3 {
        Act::Shout
    } else {
        Act::Look
    };
    start(c, i, act, s, face, t.patience);
}

fn w_id(c: &Crowd, i: usize) -> i64 {
    c.walkers[i].id
}

/// The dog barks at loud things nearby (yappers nearly always).
fn bark(c: &mut Crowd, i: usize, s: &Stimulus, u: f32) {
    let yapper = crowd_traits::dog(c.walkers[i].id) == crowd_traits::DogKind::Yapper;
    let loud = !matches!(s.cause, Cause::WrongWay | Cause::OnSidewalk);
    if let Some(d) = c.walkers[i].dog.as_mut()
        && loud
        && (yapper || u < 0.5)
    {
        d.bark_left = super::crowd_dogs::BARK_TIME * 2.0;
    }
}

fn start(c: &mut Crowd, i: usize, act: Act, s: &Stimulus, face: [f32; 2], patience: f32) {
    let left = match act {
        Act::Shout => SHOUT_TIME,
        Act::Startle => 0.9,
        _ => LOOK_TIME,
    };
    c.walkers[i].react = React {
        act,
        left,
        face,
        seen: s.id,
    };
    match act {
        Act::Flee => {
            let away = [-face[0], -face[1]];
            let p = c.walkers[i].pos;
            let to = [p[0] + away[0] * FLEE_RUN, p[1] + away[1] * FLEE_RUN];
            let to = c.walls.push_out(to, 0.3).at;
            stand_aside(c, i, Kind::Flee, to, away, 0.4, Pose::Stand);
            c.walkers[i].soc.stumble_left = 0.5;
            c.walkers[i].soc.stumble_vel = [away[0] * 2.0, away[1] * 2.0];
        }
        Act::Startle => {
            let w = &mut c.walkers[i];
            w.soc.stumble_left = 0.6;
            w.soc.stumble_vel = [-face[0] * 1.5, -face[1] * 1.5];
        }
        Act::Gawk | Act::Film => {
            let k = gawkers(c, s.id) as f32;
            let u = crowd_traits::unit(c.walkers[i].id, 31);
            let r = GAWK_RING + GAWK_SPREAD * u;
            let out = dir(s.at, c.walkers[i].pos);
            let turn = ((k % 5.0) - 2.0) * 0.3;
            let (sn, cs) = turn.sin_cos();
            let o = [out[0] * cs - out[1] * sn, out[0] * sn + out[1] * cs];
            let spot = c
                .walls
                .push_out([s.at[0] + o[0] * r, s.at[1] + o[1] * r], 0.3)
                .at;
            let time = GAWK_TIME.0 + GAWK_TIME.1 * patience;
            let pose = if act == Act::Film {
                Pose::Look
            } else {
                Pose::Stand
            };
            stand_aside(c, i, Kind::Gawk, spot, dir(spot, s.at), time, pose);
        }
        _ => {}
    }
}

/// Person `i` runs off toward `to` (kept out of buildings).
pub fn run_off(c: &mut Crowd, i: usize, to: [f32; 2]) {
    let to = c.walls.push_out(to, 0.3).at;
    let away = dir(c.walkers[i].pos, to);
    stand_aside(c, i, Kind::Flee, to, away, 0.4, Pose::Stand);
}

fn stand_aside(
    c: &mut Crowd,
    i: usize,
    kind: Kind,
    spot: [f32; 2],
    face: [f32; 2],
    left: f32,
    pose: Pose,
) {
    super::crowd_visits::cancel(c, i);
    c.free_kerb(i);
    // Neither gawkers nor people running off stand on the road.
    let mut spot = c.way.keep_on(&c.graph, spot);
    let w = &mut c.walkers[i];
    if (c.places.roads).blocked(w.pos, spot, w.ground_y as f32) {
        spot = w.pos; // the sidewalk across the road: stay on this side
    }
    let back = if kind == Kind::Flee { spot } else { w.pos };
    w.stop = Some(Stop {
        kind,
        partner: None,
        phase: Phase::Go,
        left,
        spot,
        face,
        back,
        pose,
    });
}

/// One step: notices, timers, gawkers leave once the event is over.
pub fn step(c: &mut Crowd, dt: f32, run: &[bool]) {
    super::crowd_senses::detect(c);
    super::bewohner::judge(c);
    let fresh: Vec<Stimulus> = c
        .senses
        .stimuli
        .list
        .iter()
        .filter(|s| s.age == 0.0)
        .copied()
        .collect();
    for s in &fresh {
        for i in 0..c.walkers.len() {
            if run.get(i).copied().unwrap_or(true) {
                notice(c, i, s);
            }
        }
    }
    c.senses.stimuli.step(dt);
    for i in 0..c.walkers.len() {
        tick(c, i, dt);
    }
    super::bewohner::meet(c);
    super::street_events::step(c, dt);
    super::wishes::step(c, dt);
    super::services::step(c, dt);
}

fn tick(c: &mut Crowd, i: usize, dt: f32) {
    let seen = c.walkers[i].react.seen;
    let over = c.senses.stimuli.get(seen).is_none();
    let w = &mut c.walkers[i];
    if !w.mood.free() {
        return; // shown by the event ([`super::street_cast`])
    }
    match w.react.act {
        Act::None => {}
        Act::Gawk | Act::Film | Act::Flee => {
            let kind = if w.react.act == Act::Flee {
                Kind::Flee
            } else {
                Kind::Gawk
            };
            match w.stop.as_mut() {
                Some(s) if s.kind == kind => {
                    if over && s.phase != Phase::Back {
                        s.left = s.left.min(GAWK_AFTER);
                    }
                }
                _ => w.react.act = Act::None,
            }
        }
        _ => {
            w.react.left -= dt;
            if w.react.left <= 0.0 {
                w.react.act = Act::None;
            }
        }
    }
}

/// Whether `i` stands around because of an event (a visible reason, for measurements).
pub fn reason(c: &Crowd, i: usize) -> bool {
    crowd_chat::active(c, i) || c.walkers[i].react.act != Act::None
}

#[cfg(test)]
#[path = "crowd_react_tests.rs"]
mod tests;
