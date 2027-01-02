//! People thrown, pushed or jumping over the edge of a quay: they fall into the water, go under,
//! come up, swim to the nearest way out, climb ashore and walk on. Nobody drowns. The dog on the
//! leash comes along ([`super::crowd_dog_walk`]). While it lasts the phase of the hit is
//! [`Phase::Water`] and [`Wet`] says how far they are.

use super::crowd::{Crowd, State};
use super::crowd_hit::{BODY, Hit, Phase};
use crate::water::fall;
use crate::water::query::Sample;
use crate::water::swim::{CHEST, CLIMB, FLOAT};

/// Water at a point (xz) of the map.
pub type Water = Box<dyn Fn([f32; 2]) -> Sample>;

/// Shallower water (m) is no water for somebody falling.
const SHALLOW: f32 = 0.3;
/// The railing of a bridge holds whoever is not thrown higher than this (m).
const RAILING: f32 = 0.35;
/// Swimming speed (m/s), how fast they turn (rad/s), the share of the current that drifts them.
const SPEED: f32 = 1.3;
const TURN: f32 = 3.0;
const DRIFT: f32 = 0.25;
/// Treading water before they swim off (s): from, plus longer after a knock-out.
const GASP: f32 = 0.9;
const GASP_OUT: f32 = 1.8;
/// Search for a way out while they tread water: directions (many, for a shore that runs along
/// beside them), how many of them per step, first step (m), growth of the steps, furthest (m).
const RAYS: u16 = 144;
const RAYS_A_STEP: u16 = 5;
const STEP: f32 = 0.75;
const GROW: f32 = 1.03;
const FAR: f32 = 400.0;
/// Metres of swimming a metre of wall above [`CLIMB`] is worth, and the wrong shore.
const WALL_COST: f32 = 15.0;
const SHORE_COST: f32 = 45.0;
/// This far (m) from the edge they climb, and this far behind it they stand.
const REACH: f32 = 0.35;
const INLAND: f32 = 0.7;
/// Pulling up: time (s) over a low edge, and metres a second up a higher one.
pub const CLIMB_TIME: f32 = 0.9;
const CLIMB_RATE: f32 = 1.1;
/// The way goes on at a node at most this far (m) from where they came ashore.
const NODE_NEAR: f32 = 120.0;
/// So often in a row they fall in again before water on the way back is ignored.
const AGAIN: u8 = 2;
/// Height ashore follows the ground this fast (m/s).
const SETTLE: f32 = 2.5;

/// Codes for the display and the guests, after those of [`super::crowd_dodge`] and
/// [`super::crowd_react::Act`] (`CitizenReact`).
pub const FALL: u8 = 17;
pub const SWIM: u8 = 18;
pub const ASHORE: u8 = 19;

#[derive(Clone, Copy, PartialEq, Debug, Default)]
pub enum Stage {
    #[default]
    Air,
    Under,
    Swim,
    Climb,
}

/// The way out of the water: last wet point, where they stand then, height there.
#[derive(Clone, Copy, PartialEq, Debug, Default)]
pub struct Exit {
    pub wet: [f32; 2],
    pub land: [f32; 2],
    pub edge: f32,
}

#[derive(Clone, Copy, Debug, Default)]
pub struct Wet {
    pub stage: Stage,
    /// Height of the feet (m, absolute) and speed upwards.
    pub y: f32,
    vy: f32,
    /// Seconds treading water, or climbing so far.
    time: f32,
    pub exit: Option<Exit>,
    search: Search,
    /// Swims forward (not treading water).
    pub moves: bool,
    /// Came out of the water and has not reached the own way again yet.
    pub ashore: bool,
    times: u8,
}

/// Search for the way out: next direction, best one so far with its cost.
#[derive(Clone, Copy, Debug, Default)]
struct Search {
    ray: u16,
    best: Option<(f32, Exit)>,
}

impl Wet {
    pub fn code(&self) -> u8 {
        match self.stage {
            Stage::Air | Stage::Under => FALL,
            Stage::Swim => SWIM,
            Stage::Climb => ASHORE,
        }
    }
}

fn add(a: [f32; 2], b: [f32; 2], k: f32) -> [f32; 2] {
    [a[0] + b[0] * k, a[1] + b[1] * k]
}

fn gap(a: [f32; 2], b: [f32; 2]) -> f32 {
    (a[0] - b[0]).hypot(a[1] - b[1])
}

/// Nothing but water at `p`, deep enough to fall into: no street, bridge or pavement over it.
fn open(c: &Crowd, p: [f32; 2]) -> Option<Sample> {
    let s = c.water.as_ref()?(p);
    (s.wet() && s.depth() > SHALLOW && !deck(c, p)).then_some(s)
}

/// On a street or its pavement (over water: a bridge).
fn deck(c: &Crowd, p: [f32; 2]) -> bool {
    c.way.on(&c.graph, p) || c.places.roads.on(p, c.base(p) as f32)
}

/// Height one stands at on land at `p`, whose ground is `bed`.
fn land(c: &Crowd, p: [f32; 2], bed: f32) -> f32 {
    if c.way.on(&c.graph, p) {
        return (c.base(p) + c.graph.sidewalk_y) as f32;
    }
    let base = c.base(p) as f32;
    if c.places.roads.on(p, base) {
        base
    } else {
        bed
    }
}

/// Person `i`, moved from `from` to `h.at` by a throw or jump: over open water they fall.
pub fn enter(c: &Crowd, i: usize, h: &mut Hit, from: [f32; 2]) {
    let falls = matches!(h.phase, Phase::Out(_) | Phase::Dodge(_) | Phase::Back);
    if !falls || (h.phase == Phase::Back && h.wet.times > AGAIN) || open(c, h.at).is_none() {
        return;
    }
    let bridge = deck(c, from) && c.water.as_ref().is_some_and(|w| w(from).wet());
    if bridge && h.lift < RAILING {
        h.stop_at(from);
        return;
    }
    let w = &c.walkers[i];
    let out = matches!(h.phase, Phase::Out(_));
    h.wet = Wet {
        y: w.ground_y as f32 + h.lift,
        vy: h.fall_in(),
        time: if out { -GASP_OUT } else { -GASP },
        times: h.wet.times + 1,
        ..Default::default()
    };
}

/// One step of person `i` in the water.
pub fn step(c: &mut Crowd, i: usize, h: &mut Hit, dt: f32) {
    let Some(s) = c.water.as_ref().map(|w| w(h.at)) else {
        h.phase = Phase::Back;
        return;
    };
    match h.wet.stage {
        Stage::Air | Stage::Under => sink(c, h, s, dt),
        Stage::Swim => swim(c, i, h, s, dt),
        Stage::Climb => climb(c, i, h, dt),
    }
    h.tilt = (h.tilt - 2.5 * dt).max(0.0);
    h.lift = h.wet.y - c.walkers[i].ground_y as f32;
}

fn sink(c: &Crowd, h: &mut Hit, s: Sample, dt: f32) {
    let under = h.wet.stage == Stage::Under;
    if under {
        h.slow(fall::slowed(dt));
    }
    // Along the quay or the bank, never into it.
    let to = c.walls.slide(h.at, h.ahead(dt), BODY).at;
    if c.water.as_ref().is_some_and(|w| w(to).wet()) {
        h.at = to;
    } else {
        h.slow(0.0);
    }
    let phase = if under { fall::UNDER } else { fall::AIR };
    let (p, y, vy) = fall::step(phase, h.wet.y, h.wet.vy, s.level, s.bed, false, dt);
    (h.wet.y, h.wet.vy) = (y, vy);
    h.wet.stage = match p {
        fall::AIR => Stage::Air,
        fall::UNDER => Stage::Under,
        _ => Stage::Swim,
    };
}

fn swim(c: &Crowd, i: usize, h: &mut Hit, s: Sample, dt: f32) {
    let float = (s.level - FLOAT).max(s.bed);
    h.wet.y += (float - h.wet.y) * (1.0 - (-6.0 * dt).exp());
    h.wet.time += dt;
    if h.wet.exit.is_none() {
        h.wet.exit = look(c, &mut h.wet.search, h.at, c.walkers[i].pos, s);
    }
    h.wet.moves = h.wet.time > 0.0 && h.wet.exit.is_some();
    let Some(exit) = h.wet.exit.filter(|_| h.wet.moves) else {
        return;
    };
    let d = [exit.wet[0] - h.at[0], exit.wet[1] - h.at[1]];
    let l = d[0].hypot(d[1]);
    if l < REACH {
        h.wet.stage = Stage::Climb;
        h.wet.time = 0.0;
        h.wet.moves = false;
        h.set_from(h.at, h.wet.y);
        return;
    }
    h.turn_toward(d[0].atan2(d[1]), TURN * dt);
    let k = (SPEED * dt).min(l) / l;
    let drift = if l > 3.0 { DRIFT * dt } else { 0.0 };
    let to = [
        h.at[0] + d[0] * k + s.flow.0 * drift,
        h.at[1] + d[1] * k + s.flow.1 * drift,
    ];
    let wet = |p| c.water.as_ref().is_some_and(|w| w(p).wet());
    if wet(to) {
        h.at = to;
    } else {
        // Drifted behind a corner of the bank: look again from here, after a breath.
        h.wet.exit = None;
        h.wet.time = -GASP;
    }
}

fn climb(c: &mut Crowd, i: usize, h: &mut Hit, dt: f32) {
    let Some(exit) = h.wet.exit else {
        h.phase = Phase::Back;
        return;
    };
    let (from, low) = h.start();
    let rise = (exit.edge - low).max(0.0);
    let time = CLIMB_TIME.max(rise / CLIMB_RATE);
    h.wet.time += dt;
    let k = (h.wet.time / time).min(1.0);
    // Up the wall first, over the edge at the end.
    let over = ((k - 0.55) / 0.45).clamp(0.0, 1.0);
    h.wet.y = low + (exit.edge - low) * (k / 0.75).min(1.0);
    h.at = [
        from[0] + (exit.land[0] - from[0]) * over,
        from[1] + (exit.land[1] - from[1]) * over,
    ];
    let d = [exit.land[0] - from[0], exit.land[1] - from[1]];
    h.turn_toward(d[0].atan2(d[1]), TURN * 2.0 * dt);
    if k >= 1.0 {
        h.wet.ashore = true;
        h.wet.exit = None;
        h.go_back();
        go_on(c, i, exit.land);
    }
}

/// Whoever leads their way goes on at the nearest node a dry way leads to.
fn go_on(c: &mut Crowd, i: usize, at: [f32; 2]) {
    let w = &c.walkers[i];
    if dry(c, at, w.pos) || w.follow.is_some() || w.state == State::Cross || !w.mood.free() {
        return;
    }
    let mut near: Vec<(f32, i32)> = (c.graph.nodes.iter().enumerate())
        .map(|(n, p)| (gap(*p, at), n as i32))
        .filter(|(d, _)| *d < NODE_NEAR)
        .collect();
    near.sort_by(|a, b| a.0.total_cmp(&b.0));
    let node = (near.iter().take(24))
        .find(|(_, n)| dry(c, at, c.graph.nodes[*n as usize]))
        .map(|(_, n)| *n);
    if let Some(n) = node {
        c.reset(i, n);
    }
}

/// No open water on the straight way from `a` to `b`.
fn dry(c: &Crowd, a: [f32; 2], b: [f32; 2]) -> bool {
    let l = gap(a, b);
    let n = l.ceil().max(1.0) as usize;
    (1..=n).all(|k| {
        let t = k as f32 / n as f32;
        open(c, [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]).is_none()
    })
}

/// One step of the search for the best way out for a swimmer at `at` who wants to get to `home`:
/// near, low, on the right side of the water. Without any shore in reach they get out where they
/// are.
fn look(c: &Crowd, s: &mut Search, at: [f32; 2], home: [f32; 2], here: Sample) -> Option<Exit> {
    if s.ray == 0 {
        for stairs in &c.exits {
            let d = [stairs[0] - at[0], stairs[1] - at[1]];
            let l = d[0].hypot(d[1]);
            if l > 0.1 && l < FAR {
                // Ladders and stairs are easy however high the wall is.
                let dir = [d[0] / l, d[1] / l];
                try_exit(c, at, dir, home, stairs[2], &mut s.best);
            }
        }
    }
    for _ in 0..RAYS_A_STEP {
        // In big leaps around, so a near shore is found early and cuts the other searches short.
        let a = std::f32::consts::TAU * (s.ray * 55 % RAYS) as f32 / RAYS as f32;
        try_exit(c, at, [a.sin(), a.cos()], home, 0.0, &mut s.best);
        s.ray += 1;
        if s.ray == RAYS {
            let here = Exit {
                wet: at,
                land: at,
                edge: here.bed.max(here.level),
            };
            let found = s.best.map_or(here, |b| b.1);
            *s = Search::default();
            return Some(found);
        }
    }
    None
}

/// Follows `dir` from `at` to the first land; kept in `best` if it is the better way out.
/// `stairs`: height (m) something to climb helps up there.
fn try_exit(
    c: &Crowd,
    at: [f32; 2],
    dir: [f32; 2],
    home: [f32; 2],
    stairs: f32,
    best: &mut Option<(f32, Exit)>,
) {
    let Some(water) = &c.water else { return };
    let (mut r, mut step) = (0.0, STEP);
    let mut wet = at;
    while r < FAR && best.is_none_or(|b| r < b.0) {
        r += step;
        step *= GROW;
        let p = add(at, dir, r);
        if water(p).wet() {
            wet = p;
            continue;
        }
        // The edge itself, between the last wet and the first dry point.
        let mut ashore = p;
        for _ in 0..5 {
            let mid = add(wet, [ashore[0] - wet[0], ashore[1] - wet[1]], 0.5);
            if water(mid).wet() {
                wet = mid;
            } else {
                ashore = mid;
            }
        }
        let inland = add(ashore, dir, INLAND);
        let to = if water(inland).wet() { ashore } else { inland };
        if c.walls.inside(to) {
            return;
        }
        let edge = land(c, to, water(to).bed);
        let level = water(wet).level;
        let wall = (edge - level - CLIMB.max(stairs)).max(0.0);
        let wrong = if dry(c, to, home) { 0.0 } else { SHORE_COST };
        let cost = gap(at, wet) + wall * WALL_COST + wrong;
        if best.is_none_or(|b| cost < b.0) {
            let land = to;
            *best = Some((cost, Exit { wet, land, edge }));
        }
        return;
    }
}

/// Height above the street for person `i` walking back from the shore.
pub fn walk_ashore(c: &Crowd, i: usize, h: &mut Hit, dt: f32) {
    if h.phase == Phase::Free {
        h.wet = Wet::default();
        return;
    }
    let Some(water) = &c.water else { return };
    if !h.wet.ashore || h.phase != Phase::Back {
        return;
    }
    let s = water(h.at);
    let ground = if s.wet() && !deck(c, h.at) {
        s.bed.max(s.level - CHEST)
    } else {
        land(c, h.at, s.bed)
    };
    let step = SETTLE * dt;
    h.wet.y += (ground - h.wet.y).clamp(-step, step);
    h.lift = h.wet.y - c.walkers[i].ground_y as f32;
}

#[cfg(test)]
#[path = "crowd_water_tests.rs"]
mod tests;
