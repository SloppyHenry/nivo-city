//! Pedestrians among each other: keep right when meeting (both a little, nobody stops),
//! overtake on the left or slow down behind slower people, step around people standing
//! still. Where it gets too tight exactly one of a pair waits and makes room (fixed order:
//! bigger group, then lower id goes first). Sometimes people greet each other in passing;
//! the player bumps people aside (they stumble). Only the display offset changes, the
//! walked path stays on the sidewalk graph.

use std::collections::HashMap;

use super::crowd::Crowd;
use super::crowd_dogs;
use super::crowd_moves::{greet, spread, stumble};
use super::crowd_steer::steer;
use super::crowd_visits;

/// Look-ahead (m) for avoiding, and the lateral corridor (m) for meeting someone head-on.
pub const LOOK: f32 = 4.0;
pub const CORRIDOR: f32 = 1.1;
/// The most room the sidewalk gives sideways (m).
pub const MAX_SIDE: f32 = 0.9;
/// Speed of the sideways shift in m/s.
pub const SIDE_RATE: f32 = 1.0;
/// Closer than this (m) two people would touch.
pub const PERSONAL: f32 = 0.6;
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
/// How far (m) an owner steps aside toward their dog while it sniffs or marks.
const DOG_SIDE: f32 = 0.7;
/// Share of the leader's stumble that his companions follow.
const SWAY: f32 = 0.8;

/// Social state of one person (display only; the brain walks the graph as before).
#[derive(Clone, Debug)]
pub struct Social {
    /// Lateral shift (m, positive = right of the walking direction).
    pub side: f32,
    /// Speed factor for the walk (0 = waits for someone).
    pub pace: f64,
    /// Velocity chosen in the last step (xz, m/s), see [`super::crowd_steer`].
    pub vel: [f32; 2],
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
    /// How busy it is around (0 open sidewalk, 1 crowded), see [`super::crowd_moves::room`].
    pub busy: f32,
    /// Place in the group (0 leader, 1 and 2 companions).
    pub slot: u8,
    /// Time (s) walking without getting anywhere, and time left squeezing through
    /// ([`super::crowd_steer`]).
    pub stuck: f32,
    pub squeeze: f32,
    /// Staying back from a full corner ([`super::crowd_hold`]).
    pub hold: f32,
    /// Time (s) spent waiting beside a car standing on the crossing.
    pub car_wait: f32,
}

impl Default for Social {
    fn default() -> Self {
        Self {
            side: 0.0,
            pace: 1.0,
            vel: [0.0, 0.0],
            greet_left: 0.0,
            greet_dir: [0.0, 1.0],
            stumble_left: 0.0,
            stumble_vel: [0.0, 0.0],
            stumble_off: [0.0, 0.0],
            spread: [0.0, 0.0],
            greet_pause: 0.0,
            last_met: -1,
            busy: 0.0,
            slot: 0,
            stuck: 0.0,
            squeeze: 0.0,
            hold: 0.0,
            car_wait: 0.0,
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
    /// Current walking velocity (xz, m/s); zero while standing.
    pub(crate) vel: [f32; 2],
}

/// Display offset of person `i` (lateral shift of the group leader plus own stumble).
pub fn offset(c: &Crowd, i: usize) -> [f32; 2] {
    let w = &c.walkers[i];
    if w.hit.holds() {
        return [w.hit.at[0] - w.pos[0], w.hit.at[1] - w.pos[1]];
    }
    let lead = w.follow.map_or(i, |(l, _)| l);
    let l = &c.walkers[lead];
    let r = right(l.heading);
    let s = l.soc.side + w.mood.sway;
    let (mut o, p) = (w.soc.stumble_off, w.soc.spread);
    if lead != i {
        // Companions sway along when their leader is bumped, so he doesn't slide into them.
        let lo = l.soc.stumble_off;
        o = [o[0] + lo[0] * SWAY, o[1] + lo[1] * SWAY];
    }
    let off = [r[0] * s + o[0] + p[0], r[1] * s + o[1] + p[1]];
    // On the sidewalk the shown spot stays inside it ([`super::crowd_way`]).
    // (companions also while their leader steps aside).
    let on_way = l.state != super::crowd::State::Cross && l.visit.is_none();
    let free = on_way && (l.stop.is_none() || lead != i);
    if !free || !c.way.active() {
        return off;
    }
    let at = [w.pos[0] + off[0], w.pos[1] + off[1]];
    let kept = c.way.keep_on(&c.graph, at);
    [kept[0] - w.pos[0], kept[1] - w.pos[1]]
}

/// Runs before the brains: decides shift, pace, waiting, greetings and bumps.
pub fn step(c: &mut Crowd, delta: f64, run: &[bool], bumpers: &[([f32; 2], [f32; 2])]) {
    if !c.way.squeezed && !c.walls.is_empty() {
        c.way.squeeze(&c.graph, &c.walls);
    }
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
                vel: if w.moving {
                    c.walkers[lead].soc.vel
                } else {
                    [0.0, 0.0]
                },
            }
        })
        .collect();
    let mut grid: HashMap<(i32, i32), Vec<usize>> = HashMap::new();
    for (i, s) in seen.iter().enumerate() {
        if c.walkers[i].parked || c.walkers[i].mood.rides() {
            continue; // invisible: nobody makes room for them
        }
        grid.entry(cell(s.at)).or_default().push(i);
    }
    let mut greets: Vec<(usize, usize)> = Vec::new();
    for i in 0..n {
        if !run[i] {
            continue;
        }
        stumble(c, i, delta as f32, &seen[i], bumpers);
        let near = neighbours(&grid, seen[i].at);
        let aside = super::crowd_chat::active(c, i);
        if crowd_dogs::busy(c, i) || crowd_visits::staying(c, i) || aside {
            // Waiting for the dog: step toward it, out of the way of the others.
            let w = &c.walkers[i];
            let want = match w.dog.as_ref().filter(|_| !aside && crowd_dogs::busy(c, i)) {
                Some(d) => dot(sub(d.target, w.pos), right(w.heading)).clamp(-DOG_SIDE, DOG_SIDE),
                None => 0.0,
            };
            let s = &mut c.walkers[i].soc;
            s.side = move_toward(s.side, want, SPREAD_RATE * 0.5 * delta as f32);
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
