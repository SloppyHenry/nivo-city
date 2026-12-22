//! Night life: groups stand talking in front of the pubs ([`Kind::PubDoor`], made with every
//! bar), and some who come out late walk home unsteadily for a while.

use super::crowd::{Crowd, Graph};
use super::crowd_places::{Kind, Place};
use super::crowd_react::Act;
use super::crowd_traits::unit;
use super::crowd_visits::Phase;

/// Pub hours: from and until (h).
const NIGHT: (f32, f32) = (22.0, 5.0);
/// Share of the late guests who drank too much, and how long (s) it shows.
const SHARE: f32 = 0.4;
const LONG: (f32, f32) = (90.0, 240.0);
/// Pace, sideways sway (m) and its rate (rad/s).
const PACE: f64 = 0.72;
const SWAY: f32 = 0.38;
const RATE: f32 = 1.3;
/// The group stands this far (m) beside the door and this far (m) out, on a circle of
/// this radius (m).
const BESIDE: f32 = 2.2;
const OUT: f32 = 0.9;
const RING: f32 = 0.62;
/// People in one group.
pub const GROUP: u8 = 4;

pub fn is_night(hours: f32) -> bool {
    let h = hours.rem_euclid(24.0);
    h >= NIGHT.0 || h < NIGHT.1
}

/// The spot in front of the bar `door` where people stand and talk.
pub fn door(bar: &Place, graph: &Graph) -> Option<Place> {
    let node = graph.nodes.get(bar.node as usize)?;
    let (f, s) = (bar.face, [bar.face[1], -bar.face[0]]);
    // On the side of the door the sidewalk node lies.
    let rel = [node[0] - bar.spot[0], node[1] - bar.spot[1]];
    let sign = if rel[0] * s[0] + rel[1] * s[1] < 0.0 {
        -1.0
    } else {
        1.0
    };
    let spot = [
        bar.spot[0] + s[0] * BESIDE * sign - f[0] * OUT,
        bar.spot[1] + s[1] * BESIDE * sign - f[1] * OUT,
    ];
    Some(Place {
        kind: Kind::PubDoor,
        spot,
        face: f,
        users: 0,
        node: bar.node,
        line: Vec::new(),
        hang: 0,
    })
}

/// Share of passers-by who go out at night, how far (m) a pub may be before distance
/// matters, and how much more a door draws per person already there.
const OUTINGS: f64 = 0.5;
const PUB_RANGE: f32 = 60.0;
const COMPANY: f32 = 3.0;
/// People appear as guests of a pub this near (m).
const PUB_NEAR: f32 = 30.0;

/// The pub (or the group in front of one) a passer-by at `from` goes to, if they go out.
pub fn outing(c: &mut Crowd, from: [f32; 2], party: u8) -> Option<usize> {
    if !is_night(c.places.hours) {
        return None;
    }
    let pubs: Vec<(usize, f32)> = (0..c.places.list.len())
        .filter(|&k| matches!(c.places.list[k].kind, Kind::Bar | Kind::PubDoor))
        .filter(|&k| c.places.weight(k) > 0.0 && c.places.room(k))
        .filter(|&k| c.places.list[k].kind == Kind::Bar || room(c, k, party))
        .map(|k| {
            let p = &c.places.list[k];
            let d = (p.spot[0] - from[0]).hypot(p.spot[1] - from[1]) / PUB_RANGE;
            let there = p.users as f32 + c.places.coming[k] as f32;
            let door = (p.kind == Kind::PubDoor) as u8 as f32;
            (k, (1.0 + door) * (1.0 + COMPANY * there) / (1.0 + d * d))
        })
        .collect();
    if pubs.is_empty() || c.rng.randf() >= OUTINGS {
        return None;
    }
    let k = super::crowd_trip::pick(c, &pubs)?;
    c.places.coming[k] = c.places.coming[k].saturating_add(1);
    Some(k)
}

/// At night person `i`, just put at `at` out of sight, is one of the guests of a pub close
/// by: standing in front of it, or inside if the group is complete.
pub fn appear(c: &mut Crowd, i: usize, at: [f32; 2]) -> bool {
    if !is_night(c.places.hours) {
        return false;
    }
    let party = c.walkers[i].party;
    let fits = |k: &usize| match c.places.list[*k].kind {
        Kind::PubDoor => room(c, *k, party) && c.places.weight(*k) > 0.0,
        Kind::Bar => c.places.room(*k),
        _ => false,
    };
    let y = c.walkers[i].ground_y as f32;
    let fits = |k: &usize| fits(k) && !c.places.roads.blocked(at, c.places.list[*k].spot, y);
    let order = |&k: &usize| c.places.list[k].kind == Kind::PubDoor;
    let Some(k) = c.places.near(at, PUB_NEAR).filter(fits).max_by_key(order) else {
        return false;
    };
    if c.rng.randf() >= OUTINGS || !super::crowd_visits::book(c, i, k, true) {
        return false;
    }
    let part = c.rng.randf() as f32;
    let w = &mut c.walkers[i];
    if let Some(v) = w.visit.as_mut() {
        v.phase = Phase::Stay;
        v.left *= 0.3 + 0.7 * part; // came some time ago
        w.pos = v.spot;
        w.moving = false;
    }
    true
}

/// Whether a party of `n` still fits into the group at pub door `k` (companions count).
pub fn room(c: &Crowd, k: usize, n: u8) -> bool {
    let here = |w: &&super::crowd_person::Walker| w.visit.as_ref().is_some_and(|v| v.place == k);
    let there: u8 = c.walkers.iter().filter(here).map(|w| w.party).sum();
    there + n <= GROUP
}

/// Standing spot `n` of a group around `p` and the way to its middle.
pub fn in_ring(p: &Place, n: u8) -> ([f32; 2], [f32; 2]) {
    let a = n as f32 / GROUP as f32 * std::f32::consts::TAU + 0.4;
    let o = [a.sin(), a.cos()];
    (
        [p.spot[0] + o[0] * RING, p.spot[1] + o[1] * RING],
        [-o[0], -o[1]],
    )
}

/// One step: who drinks late, and how those walk who had too much.
pub fn step(c: &mut Crowd, dt: f32, run: &[bool]) {
    let night = is_night(c.places.hours);
    for (i, &go) in run.iter().enumerate().take(c.walkers.len()) {
        if !go || (!night && c.walkers[i].mood.drunk <= 0.0) {
            continue;
        }
        let w = &c.walkers[i];
        let at_bar = w.visit.as_ref().is_some_and(|v| {
            v.phase == Phase::Stay
                && matches!(c.places.list[v.place].kind, Kind::Bar | Kind::PubDoor)
        });
        let w = &mut c.walkers[i];
        if at_bar {
            if night && w.follow.is_none() && unit(w.id, 61) < SHARE {
                w.mood.drunk = LONG.0 + (LONG.1 - LONG.0) * unit(w.id, 62);
            }
            w.mood.sway = 0.0;
        } else if w.mood.drunk > 0.0 {
            w.mood.drunk = (w.mood.drunk - dt).max(0.0);
            let fade = (w.mood.drunk / 10.0).min(1.0);
            w.mood.sway = (w.mood.drunk * RATE).sin() * SWAY * fade;
            w.mood.rush *= PACE;
        }
    }
}

/// Whether person `i` walks unsteadily right now (shown as [`Act::Drunk`]).
pub fn shows(c: &Crowd, i: usize) -> bool {
    let w = &c.walkers[i];
    w.mood.drunk > 0.0 && w.react.act == Act::None && w.visit.is_none() && w.moving
}

#[cfg(test)]
#[path = "crowd_night_tests.rs"]
mod tests;
