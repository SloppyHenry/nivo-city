//! Standing aside on the sidewalk for a reason: two acquaintances (with whoever walks
//! with them) chatting face to face, someone looking into a shop window or at their
//! phone, two dog owners letting their dogs sniff. The person steps to the house side
//! of the sidewalk, stands there, and steps back onto their way afterwards; the others
//! walk past (they see someone standing). Who starts what: [`super::crowd_meet`].

use super::crowd::{Crowd, Graph, Walker};
use super::crowd_places::Pose;
use super::crowd_social::GREET_TIME;

/// Close enough (m) to the spot or the way back.
const ARRIVE: f32 = 0.06;
/// Pace while stepping aside or back.
const STEP_PACE: f32 = 0.75;
/// Pace while running off ([`Kind::Flee`]).
const FLEE_PACE: f32 = 2.2;
/// Nobody stops where more than this many people are within this distance (m), themselves
/// included ([`full`]).
const MOST_AROUND: usize = 4;
const ROOM_AROUND: f32 = 4.0;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Kind {
    /// Talking with an acquaintance.
    Chat,
    /// Looking into a shop window or at a poster, or at the phone.
    Look,
    /// Waiting while the dog sniffs another dog; `pose` says whether the owners talk.
    Dog,
    /// Standing around something that happened ([`super::crowd_react`]).
    Gawk,
    /// Running off from danger: fast to the spot, then on without walking back.
    Flee,
    /// Taking part in a street event ([`super::street_cast`]), which ends it.
    Cast,
    /// Waiting for the rain to ease off, close to a wall ([`super::crowd_weather`]).
    Shelter,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Phase {
    Go,
    Stay,
    Back,
}

#[derive(Clone, Debug)]
pub struct Stop {
    pub kind: Kind,
    /// The other one (leader index) for chats and dog meetings.
    pub partner: Option<usize>,
    pub phase: Phase,
    /// Time (s) still to stay.
    pub left: f32,
    pub spot: [f32; 2],
    pub face: [f32; 2],
    /// Where the person left their way.
    pub back: [f32; 2],
    pub pose: Pose,
}

/// Whether person `i` (or their leader) stands aside right now (or is about to).
pub fn active(c: &Crowd, i: usize) -> bool {
    let lead = c.walkers[i].follow.map_or(i, |(l, _)| l);
    c.walkers[lead].stop.is_some()
}

/// A visible reason for standing still (measurements).
pub fn reason(c: &Crowd, i: usize) -> bool {
    active(c, i)
}

/// Pose and facing of `i` while standing aside; companions join a chat (every other one
/// talks), otherwise they just stand.
pub fn pose(c: &Crowd, i: usize) -> Option<(Pose, [f32; 2])> {
    let lead = c.walkers[i].follow.map_or(i, |(l, _)| l);
    let s = c.walkers[lead].stop.as_ref()?;
    if s.phase != Phase::Stay {
        return None;
    }
    if lead == i {
        return Some((s.pose, s.face));
    }
    let talks = s.kind == Kind::Chat && c.walkers[i].soc.slot == 1;
    let pose = if talks { Pose::Talk } else { Pose::Stand };
    Some((pose, c.walkers[i].heading))
}

/// Walks toward `to` at `speed` (m this step); true when there.
fn step(w: &mut Walker, to: [f32; 2], speed: f32) -> bool {
    let d = [to[0] - w.pos[0], to[1] - w.pos[1]];
    let l = (d[0] * d[0] + d[1] * d[1]).sqrt();
    if l <= speed.max(ARRIVE) {
        w.pos = to;
        return true;
    }
    w.moving = true;
    w.heading = [d[0] / l, d[1] / l];
    w.pos = [w.pos[0] + d[0] / l * speed, w.pos[1] + d[1] / l * speed];
    false
}

/// One step of a person standing aside (instead of walking their way).
pub fn walk(w: &mut Walker, delta: f64, graph: &Graph) {
    let Some(mut s) = w.stop.take() else {
        return;
    };
    let dt = delta as f32;
    let pace = if s.kind == Kind::Flee {
        FLEE_PACE
    } else {
        STEP_PACE
    };
    let speed = w.speed as f32 * pace * dt;
    match s.phase {
        Phase::Go => {
            if step(w, s.spot, speed) {
                s.phase = Phase::Stay;
                w.moving = false;
                w.heading = s.face;
            }
        }
        Phase::Stay => {
            w.moving = false;
            w.heading = s.face;
            s.left -= dt;
            if s.left <= 0.0 {
                s.phase = Phase::Back;
                if matches!(s.kind, Kind::Chat | Kind::Dog) {
                    // Goodbye wave.
                    w.soc.greet_left = GREET_TIME;
                    w.soc.greet_dir = s.face;
                }
            }
        }
        Phase::Back => {
            if step(w, s.back, speed) {
                let t = graph.nodes[w.target as usize];
                let d = [t[0] - w.pos[0], t[1] - w.pos[1]];
                let l = (d[0] * d[0] + d[1] * d[1]).sqrt();
                if l > 1e-3 {
                    w.heading = [d[0] / l, d[1] / l];
                }
                w.moving = true;
                return; // stop over
            }
        }
    }
    w.stop = Some(s);
}

/// A chat or dog meeting ends for both once one of them leaves.
pub fn sync(c: &mut Crowd) {
    for i in 0..c.walkers.len() {
        let Some(s) = c.walkers[i].stop.as_ref() else {
            continue;
        };
        let (Some(j), Phase::Stay) = (s.partner, s.phase) else {
            continue;
        };
        let gone = c.walkers[j]
            .stop
            .as_ref()
            .is_none_or(|o| o.partner != Some(i) || o.phase == Phase::Back);
        if gone {
            c.walkers[i].stop.as_mut().unwrap().left = 0.0;
        }
    }
}

/// Ends whatever person `i` stands aside for at once (moved, knocked over, parked).
pub fn cancel(c: &mut Crowd, i: usize) {
    c.walkers[i].stop = None;
}

/// Whether more people than a small group are around `at` already: nobody else stops there.
pub fn full(c: &Crowd, at: [f32; 2]) -> bool {
    around(c, at, ROOM_AROUND) > MOST_AROUND
}

/// People in the open within `r` of `at`.
pub fn around(c: &Crowd, at: [f32; 2], r: f32) -> usize {
    let close = |w: &Walker| !w.parked && (w.pos[0] - at[0]).hypot(w.pos[1] - at[1]) < r;
    (c.walkers.iter().enumerate())
        .filter(|(i, w)| close(w) && !super::crowd_visits::indoors(c, *i, 0.0))
        .count()
}

/// Number of chats and dog meetings within `r` m of `at`.
pub fn near(c: &Crowd, at: [f32; 2], r: f32) -> usize {
    c.walkers
        .iter()
        .filter_map(|w| w.stop.as_ref())
        .filter(|s| s.partner.is_some())
        .filter(|s| (s.spot[0] - at[0]).powi(2) + (s.spot[1] - at[1]).powi(2) < r * r)
        .count()
}

#[cfg(test)]
mod tests {
    use super::super::rng::GodotRng;
    use super::*;

    #[test]
    fn steps_aside_stays_and_returns() {
        let graph = Graph {
            nodes: vec![[0.0, 0.0], [0.0, 30.0]],
            neighbors: vec![vec![1], vec![0]],
            ..Default::default()
        };
        let mut c = Crowd::new(graph, GodotRng::new(1));
        c.add(0, 1.4, 0);
        let w = &mut c.walkers[0];
        w.pos = [0.0, 5.0];
        w.stop = Some(Stop {
            kind: Kind::Look,
            partner: None,
            phase: Phase::Go,
            left: 2.0,
            spot: [0.7, 5.0],
            face: [1.0, 0.0],
            back: [0.0, 5.0],
            pose: Pose::Look,
        });
        let mut stayed = 0;
        for _ in 0..200 {
            walk(&mut c.walkers[0], 0.05, &c.graph);
            stayed += pose(&c, 0).is_some() as usize;
        }
        assert!(c.walkers[0].stop.is_none(), "still aside");
        assert!((35..=45).contains(&stayed), "stayed {stayed} steps");
        assert_eq!(c.walkers[0].pos, [0.0, 5.0]);
    }
}
