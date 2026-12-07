//! Pedestrians among each other: keep right when meeting (both a little, nobody stops),
//! overtake on the left or slow down behind slower people, step around people standing
//! still. Where it gets too tight exactly one of a pair waits and makes room (fixed order:
//! bigger group, then lower id goes first). Sometimes people greet each other in passing;
//! the player bumps people aside (they stumble). Only the display offset changes, the
//! walked path stays on the sidewalk graph.

use std::collections::HashMap;

use super::crowd::{Crowd, State};
use super::crowd_dogs;
use super::crowd_moves::{greet, spread, stumble};

/// Look-ahead in m and lateral corridor in which someone counts as in the way.
pub const LOOK: f32 = 4.0;
pub const CORRIDOR: f32 = 1.1;
/// Shift to the right when meeting someone, and the most room the sidewalk gives.
pub const KEEP_RIGHT: f32 = 0.55;
pub const MAX_SIDE: f32 = 0.9;
/// Speed of the sideways shift in m/s.
pub const SIDE_RATE: f32 = 1.0;
/// Closer than this (m) two people would touch.
pub const PERSONAL: f32 = 0.6;
/// Waiting for someone to pass ends after this time at the latest (s).
pub const YIELD_MAX: f64 = 2.5;
/// Chance that two people meeting closely greet each other, and how long it lasts (s).
pub const GREET_CHANCE: f64 = 0.025;
/// A person greets at most once in this time (s).
pub const GREET_PAUSE: f32 = 25.0;
/// Standing people spread out to this distance (m) at this rate (m/s); up to this far.
pub const SPREAD_RATE: f32 = 1.2;
pub const SPREAD_MAX: f32 = 1.6;
pub const GREET_TIME: f32 = 1.6;
pub const GREET_RANGE: f32 = 3.0;
/// Player bump: reach (m), minimum player speed (m/s), stumble time (s) and push.
pub const BUMP_RANGE: f32 = 0.65;
pub const BUMP_SPEED: f32 = 1.2;
pub const STUMBLE_TIME: f32 = 0.9;
pub const STUMBLE_PUSH: f32 = 1.4;
/// How quickly the stumble push dies down (1/s) and the way back to the path (m/s).
pub const STUMBLE_DAMP: f32 = 4.0;
pub const RETURN_RATE: f32 = 0.6;
const CELL: f32 = 4.0;

/// Social state of one person (display only; the brain walks the graph as before).
#[derive(Clone, Debug)]
pub struct Social {
    /// Lateral shift (m, positive = right of the walking direction).
    pub side: f32,
    /// Speed factor for the walk (0 = waits for someone).
    pub pace: f64,
    pub yield_left: f64,
    pub greet_left: f32,
    pub greet_dir: [f32; 2],
    pub stumble_left: f32,
    pub stumble_vel: [f32; 2],
    pub stumble_off: [f32; 2],
    /// Personal space while standing (offset in m, back to 0 when walking on).
    pub spread: [f32; 2],
    pub greet_pause: f32,
    /// Last person met (greeting is rolled once per encounter).
    pub last_met: i64,
}

impl Default for Social {
    fn default() -> Self {
        Self {
            side: 0.0,
            pace: 1.0,
            yield_left: 0.0,
            greet_left: 0.0,
            greet_dir: [0.0, 1.0],
            stumble_left: 0.0,
            stumble_vel: [0.0, 0.0],
            stumble_off: [0.0, 0.0],
            spread: [0.0, 0.0],
            greet_pause: 0.0,
            last_met: -1,
        }
    }
}

pub(crate) fn dot(a: [f32; 2], b: [f32; 2]) -> f32 {
    a[0] * b[0] + a[1] * b[1]
}

pub(crate) fn sub(a: [f32; 2], b: [f32; 2]) -> [f32; 2] {
    [a[0] - b[0], a[1] - b[1]]
}

pub(crate) fn norm(v: [f32; 2]) -> [f32; 2] {
    let l = dot(v, v).sqrt();
    if l > 1e-6 {
        [v[0] / l, v[1] / l]
    } else {
        [0.0, 0.0]
    }
}

/// Right of the walking direction `h` (xz, y up).
pub fn right(h: [f32; 2]) -> [f32; 2] {
    [-h[1], h[0]]
}

pub(crate) fn move_toward(from: f32, to: f32, step: f32) -> f32 {
    if (to - from).abs() <= step {
        to
    } else {
        from + (to - from).signum() * step
    }
}

/// One person as the others see them this frame.
#[derive(Clone, Copy)]
pub(crate) struct Seen {
    pub(crate) at: [f32; 2],
    pub(crate) head: [f32; 2],
    pub(crate) moving: bool,
    pub(crate) rank: (usize, i64),
    pub(crate) leader: bool,
}

/// Display offset of person `i` (lateral shift of the group leader plus own stumble).
pub fn offset(c: &Crowd, i: usize) -> [f32; 2] {
    let w = &c.walkers[i];
    let lead = w.follow.map_or(i, |(l, _)| l);
    let l = &c.walkers[lead];
    let r = right(l.heading);
    let s = l.soc.side;
    let (o, p) = (w.soc.stumble_off, w.soc.spread);
    [r[0] * s + o[0] + p[0], r[1] * s + o[1] + p[1]]
}

/// Runs before the brains: decides shift, pace, waiting, greetings and bumps.
pub fn step(c: &mut Crowd, delta: f64, run: &[bool], bumpers: &[([f32; 2], [f32; 2])]) {
    let n = c.walkers.len();
    let mut group = vec![1usize; n];
    for w in &c.walkers {
        if let Some((l, _)) = w.follow {
            group[l] += 1;
        }
    }
    let seen: Vec<Seen> = (0..n)
        .map(|i| {
            let w = &c.walkers[i];
            let o = offset(c, i);
            let lead = w.follow.map_or(i, |(l, _)| l);
            Seen {
                at: [w.pos[0] + o[0], w.pos[1] + o[1]],
                head: w.heading,
                moving: w.moving,
                rank: (group[lead], -(c.walkers[lead].id)),
                leader: w.follow.is_none(),
            }
        })
        .collect();
    let mut grid: HashMap<(i32, i32), Vec<usize>> = HashMap::new();
    for (i, s) in seen.iter().enumerate() {
        grid.entry(cell(s.at)).or_default().push(i);
    }
    let mut greets: Vec<(usize, usize)> = Vec::new();
    for i in 0..n {
        if !run[i] {
            continue;
        }
        stumble(c, i, delta as f32, &seen[i], bumpers);
        let near = neighbours(&grid, seen[i].at);
        if crowd_dogs::busy(c, i) {
            continue;
        }
        spread(c, i, delta as f32, &seen, &near);
        if !seen[i].leader {
            continue;
        }
        if let Some(j) = steer(c, i, delta, &seen, &near, bumpers) {
            greets.push((i, j));
        }
    }
    for (i, j) in greets {
        greet(c, i, j, &seen);
    }
}

fn cell(p: [f32; 2]) -> (i32, i32) {
    ((p[0] / CELL).floor() as i32, (p[1] / CELL).floor() as i32)
}

fn neighbours(grid: &HashMap<(i32, i32), Vec<usize>>, p: [f32; 2]) -> Vec<usize> {
    let (cx, cz) = cell(p);
    let mut out = Vec::new();
    for dx in -1..=1 {
        for dz in -1..=1 {
            if let Some(v) = grid.get(&(cx + dx, cz + dz)) {
                out.extend_from_slice(v);
            }
        }
    }
    out
}

/// Shift and pace of leader `i`; returns someone met closely head-on (for a greeting).
fn steer(
    c: &mut Crowd,
    i: usize,
    delta: f64,
    seen: &[Seen],
    near: &[usize],
    bumpers: &[([f32; 2], [f32; 2])],
) -> Option<usize> {
    let me = seen[i];
    let walking = matches!(c.walkers[i].state, State::Walk | State::Cross) && me.moving;
    let r = right(me.head);
    let mut want: f32 = 0.0;
    let mut pace: f64 = 1.0;
    let mut wait = false;
    let mut met = None;
    let others = near
        .iter()
        .filter(|&&j| j != i && c.walkers[j].follow.is_none_or(|(l, _)| l != i))
        .map(|&j| (Some(j), seen[j]));
    let players = bumpers.iter().map(|&(at, v)| {
        let head = norm(v);
        (
            None,
            Seen {
                at,
                head,
                moving: dot(v, v) > 0.01,
                rank: (usize::MAX, 0),
                leader: true,
            },
        )
    });
    let mut close = false;
    for (j, o) in others.chain(players) {
        let rel = sub(o.at, me.at);
        let ahead = dot(rel, me.head);
        let lat = dot(rel, r);
        if ahead > -0.2 && dot(rel, rel) < (PERSONAL + 0.1) * (PERSONAL + 0.1) && o.rank > me.rank {
            // Nearly touching: the lower-ranked steps aside fully and slows down.
            close = true;
            want = if lat > 0.0 { -MAX_SIDE } else { MAX_SIDE };
            pace = pace.min(0.3);
            continue;
        }
        if close || ahead <= 0.0 || ahead > LOOK || lat.abs() > CORRIDOR {
            continue;
        }
        let along = dot(me.head, o.head);
        if o.moving && along < -0.3 {
            // Head-on: both keep right (the agreement), nobody has to stop.
            want = want.max(KEEP_RIGHT);
            let room = lat - (c.walkers[i].soc.side - KEEP_RIGHT);
            if ahead < 1.5 && room.abs() < PERSONAL && o.rank > me.rank {
                wait = true;
                want = MAX_SIDE;
            }
            if ahead < GREET_RANGE && j.is_some() {
                met = j;
            }
        } else if o.moving && along > 0.3 {
            // Same way: overtake on the left, slow down if there is no room.
            if ahead < 2.0 && lat.abs() < PERSONAL {
                want = want.min(-KEEP_RIGHT);
                if ahead < 1.0 {
                    pace = pace.min(0.5);
                }
            }
        } else if ahead < 2.0 {
            // Standing or crossing: step around on the side away from them.
            let away = if lat > 0.0 { -1.0 } else { 1.0 };
            want = if want == 0.0 { away * KEEP_RIGHT } else { want };
            if ahead < PERSONAL && lat.abs() < PERSONAL * 0.5 {
                pace = pace.min(0.2);
            }
        }
    }
    let s = &mut c.walkers[i].soc;
    if wait && walking && s.yield_left < YIELD_MAX {
        s.yield_left += delta;
        pace = 0.0;
    } else if !wait {
        s.yield_left = 0.0;
    }
    if s.stumble_left > 0.0 {
        pace = 0.0;
    }
    s.pace = pace;
    s.side = move_toward(
        s.side,
        want.clamp(-MAX_SIDE, MAX_SIDE),
        SIDE_RATE * delta as f32,
    );
    met
}
