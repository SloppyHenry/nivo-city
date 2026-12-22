//! How a walking person avoids others: ORCA ([`super::orca`]) picks the velocity that
//! hits nobody within [`TAU`] seconds and is closest to walking on, with a slight lean
//! to the right (so two people meeting both keep right). The person stays on their
//! sidewalk path: the velocity becomes pace along the path and a sideways shift within
//! the sidewalk. Groups avoid as a whole.

use super::crowd::{Crowd, State};
use super::crowd_dogs;
use super::crowd_social::{
    CORRIDOR, GREET_RANGE, LOOK, MAX_SIDE, SIDE_RATE, Seen, dot, right, sub,
};
use super::crowd_traits;
use super::crowd_visits::{Stage, Visit};
use super::orca::{self, Line};

/// Time horizon (s): collisions further ahead do not matter yet.
pub const TAU: f32 = 2.0;
/// Two people closer than this (m, centre to centre) would touch.
pub const RADIUS: f32 = 0.75;
/// Lean to the right (m/s) and pull back to the middle of the path (1/s).
const LEAN: f32 = 0.12;
const CENTER: f32 = 0.5;
/// How fast (m/s) the sideways shift goes back to the path while not walking it (at a
/// place, at the kerb), so a spot is stood on exactly.
const SETTLE: f32 = 0.6;
/// Time (s) in which the sideways shift may reach the edge of the sidewalk.
const EDGE_TIME: f32 = 0.4;
/// Below this pace a walking person counts as stuck; after [`STUCK_TIME`] s they squeeze
/// past the others for [`SQUEEZE_TIME`] s at [`SQUEEZE_PACE`] (ORCA alone can lock a
/// dense crowd for good: everybody waits for everybody).
const STUCK_PACE: f64 = 0.15;
const STUCK_TIME: f32 = 2.0;
const SQUEEZE_TIME: f32 = 2.5;
const SQUEEZE_PACE: f64 = 0.55;
/// Two people already too close part within this time (s), not within one frame: a hard
/// push every frame against the pull back to the own lane made one of them jitter.
const PART_TIME: f32 = 0.6;
/// The sideways speed follows the avoidance with this rate (1/s), so it does not flip
/// from frame to frame.
const SIDE_EASE: f32 = 6.0;
/// Longest wait (s) beside a car standing on the crossing.
const CAR_WAIT: f32 = 6.0;

/// Pace and sideways shift of leader `i`; returns someone met head-on (for a greeting).
pub(crate) fn steer(
    c: &mut Crowd,
    i: usize,
    delta: f64,
    seen: &[Seen],
    near: &[usize],
    bumpers: &[([f32; 2], [f32; 2])],
) -> Option<usize> {
    let me = seen[i];
    let w = &c.walkers[i];
    let held = w.soc.hold > 0.0;
    let walking = matches!(w.state, State::Walk | State::Cross) && me.moving && !held;
    let dt = (delta as f32).max(1e-3);
    let (h, r) = (me.head, right(me.head));
    let speed = w.speed as f32;
    let side = w.soc.side;
    let on_way = w.state == State::Walk && w.visit.is_none();
    let room = if on_way {
        c.way.side_room(w.current, w.target)
    } else {
        MAX_SIDE
    };
    let mut lines = edges(h, r, side, room);
    let hard = lines.len();
    let members: Vec<[f32; 2]> = near
        .iter()
        .filter(|&&j| j == i || c.walkers[j].follow.is_some_and(|(l, _)| l == i))
        .map(|&j| seen[j].at)
        .collect();
    let mut met = None;
    for (j, o) in others(c, i, seen, near, bumpers) {
        let rel = members
            .iter()
            .map(|&m| sub(o.at, m))
            .min_by(|a, b| dot(*a, *a).total_cmp(&dot(*b, *b)))
            .unwrap_or_else(|| sub(o.at, me.at));
        if dot(rel, rel) > LOOK * LOOK {
            continue;
        }
        let steers = j.is_some_and(|j| o.leader && o.moving && !crowd_dogs::busy(c, j));
        let share = if steers { 0.5 } else { 1.0 };
        let part = dt.max(PART_TIME);
        lines.push(orca::line(rel, w.soc.vel, o.vel, RADIUS, TAU, part, share));
        let ahead = dot(rel, h);
        if o.moving
            && dot(h, o.head) < -0.3
            && ahead > 0.0
            && ahead < GREET_RANGE
            && dot(rel, r).abs() < CORRIDOR
            && j.is_some()
        {
            met = j;
        }
    }
    if on_way && walking {
        props(c, me.at, side, room, &mut lines, (w.soc.vel, h, dt));
    }
    // Everybody keeps to their own lane on the sidewalk, so the way is not one line.
    let want = if on_way {
        crowd_traits::of(w.id).lane.clamp(-room * 0.7, room * 0.7)
    } else {
        0.0
    };
    let lean = LEAN - (side - want) * CENTER;
    let pref = [h[0] * speed + r[0] * lean, h[1] * speed + r[1] * lean];
    let v = if walking {
        orca::solve(&lines, hard, speed * 1.05, pref)
    } else {
        [0.0, 0.0]
    };
    let fwd = dot(v, h);
    let last = dot(w.soc.vel, r);
    let lat = last + (dot(v, r) - last) * (1.0 - libm::expf(-SIDE_EASE * dt));
    // Queueing at a counter: waiting there is meant, no squeezing. At doors people coming
    // out and going in squeeze past each other, otherwise they block it for good.
    let queues = |v: &Visit| v.stage == Stage::Line;
    let free = walking && !c.walkers[i].visit.as_ref().is_some_and(queues);
    let car = walking && !on_way && super::crowd_cars::ahead(&c.traffic, me.at, h);
    let s = &mut c.walkers[i].soc;
    s.pace = if s.stumble_left > 0.0 || speed <= 0.0 {
        0.0
    } else {
        f64::from((fwd / speed).clamp(0.0, 1.0))
    };
    unstick(s, free, dt);
    // Not through a car standing on the crossing, but not forever either.
    s.car_wait = if car { s.car_wait + dt } else { 0.0 };
    if car && s.car_wait < CAR_WAIT {
        s.pace = 0.0;
    }
    s.side = if walking {
        (side + lat * dt).clamp(-room, room)
    } else {
        super::crowd_social::move_toward(side, 0.0, SETTLE * dt)
    };
    let along = speed * s.pace as f32;
    s.vel = [h[0] * along + r[0] * lat, h[1] * along + r[1] * lat];
    met
}

/// Half width (m) of a person passing a lamp or trunk, and how far ahead those count (m).
const PASS: f32 = 0.3;
const PROP_LOOK: f32 = 3.0;

/// Walk around lamps, trunks and benches as far as the sidewalk leaves room for it: what
/// blocks the whole band (and what lies behind) does not count, so nobody gets stuck.
fn props(
    c: &Crowd,
    at: [f32; 2],
    side: f32,
    room: f32,
    lines: &mut Vec<Line>,
    (vel, h, dt): ([f32; 2], [f32; 2], f32),
) {
    for k in c.props.ids_within(at, PROP_LOOK) {
        let rel = sub(c.props.points[k as usize], at);
        let r = c.prop_radii[k as usize] + PASS;
        let lat = side + dot(rel, right(h));
        let fits = lat + r < room || lat - r > -room;
        if fits && dot(rel, h) > 0.0 {
            let part = dt.max(PART_TIME);
            lines.push(orca::line(rel, vel, [0.0, 0.0], r, TAU, part, 1.0));
        }
    }
}

/// Counts how long `s` walks without getting anywhere and lets them squeeze through.
fn unstick(s: &mut super::crowd_social::Social, walking: bool, dt: f32) {
    if s.squeeze > 0.0 {
        s.squeeze -= dt;
        if s.stumble_left <= 0.0 {
            s.pace = s.pace.max(SQUEEZE_PACE);
        }
        return;
    }
    if walking && s.pace < STUCK_PACE {
        s.stuck += dt;
        if s.stuck >= STUCK_TIME {
            s.stuck = 0.0;
            s.squeeze = SQUEEZE_TIME;
        }
    } else {
        s.stuck = 0.0;
    }
}

/// Never walk back, never shift faster than [`SIDE_RATE`] or past the sidewalk (`room`
/// to either side of the path).
fn edges(h: [f32; 2], r: [f32; 2], side: f32, room: f32) -> Vec<Line> {
    let to_right = ((room - side) / EDGE_TIME).clamp(0.0, SIDE_RATE);
    let to_left = ((room + side) / EDGE_TIME).clamp(0.0, SIDE_RATE);
    vec![
        orca::limit([-h[0], -h[1]], 0.0),
        orca::limit(r, to_right),
        orca::limit([-r[0], -r[1]], to_left),
    ]
}

/// Everyone `i` has to mind: people nearby except its own companions, and players.
fn others<'a>(
    c: &'a Crowd,
    i: usize,
    seen: &'a [Seen],
    near: &'a [usize],
    bumpers: &'a [([f32; 2], [f32; 2])],
) -> impl Iterator<Item = (Option<usize>, Seen)> + 'a {
    let people = near
        .iter()
        .filter(move |&&j| j != i && c.walkers[j].follow.is_none_or(|(l, _)| l != i))
        .map(|&j| (Some(j), seen[j]));
    // Other people's dogs stopped to sniff or mark: walk around them and the leash,
    // not through. (Walking dogs keep beside their owner, who is avoided anyway.)
    let dogs = near
        .iter()
        .filter(move |&&j| j != i && c.walkers[j].follow.is_none_or(|(l, _)| l != i))
        .filter_map(move |&j| {
            let d = c.walkers[j]
                .dog
                .as_ref()
                .filter(|d| d.placed && d.act != crowd_dogs::Act::Walk)?;
            let seen = Seen {
                at: d.pos,
                rank: (usize::MAX, 0),
                leader: false,
                ..seen[j]
            };
            Some((None, seen))
        });
    let players = bumpers.iter().map(|&(at, v)| {
        let head = super::crowd_social::norm(v);
        let seen = Seen {
            at,
            head,
            moving: dot(v, v) > 0.01,
            rank: (usize::MAX, 0),
            leader: true,
            vel: v,
        };
        (None, seen)
    });
    // Parked cars: still points along their kerb-side edge.
    let cars = c
        .cars
        .within(seen[i].at, super::crowd_social::LOOK)
        .map(|at| {
            let seen = Seen {
                at,
                head: [0.0, 0.0],
                moving: false,
                rank: (usize::MAX, 0),
                leader: false,
                vel: [0.0, 0.0],
            };
            (None, seen)
        });
    people.chain(dogs).chain(players).chain(cars)
}
