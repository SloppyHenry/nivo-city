//! Night life: groups stand talking in front of the pubs ([`Kind::PubDoor`], beside the door
//! of every bar and club, [`super::crowd_venue`]), and some who come out late walk home unsteadily for a while.

use super::crowd::Crowd;
use super::crowd_places::{Kind, Place};
use super::crowd_react::Act;
use super::crowd_traits::unit;
use super::crowd_venue::{busy, is_venue};
use super::crowd_visits::{Phase, Stage};

/// Pub hours: from and until (h).
const NIGHT: (f32, f32) = (22.0, 5.0);
/// Share of the late guests who drank too much, and how long (s) it shows.
const SHARE: f32 = 0.4;
const LONG: (f32, f32) = (90.0, 240.0);
/// Pace, sideways sway (m) and its rate (rad/s).
const PACE: f64 = 0.72;
const SWAY: f32 = 0.38;
const RATE: f32 = 1.3;
/// Nobody steps out of a venue while more than this many people are this near (m) its door.
const MOST_AT_DOOR: usize = 4;
const DOORWAY: f32 = 3.5;
/// They look again after this time (s); this share of them goes out all the same.
const LOOK_AGAIN: f32 = 1.5;
const PUSHES_OUT: f64 = 0.06;
/// About to step out: within this time (s).
const STEP: f32 = 0.2;
/// A group stands on a circle of this radius (m).
const RING: f32 = 0.62;
/// Share of the people in front of a venue who smoke.
const SMOKERS: f32 = 0.35;
/// Someone who goes out changes between inside and the group outside this many times.
const ROUNDS: (i32, i32) = (1, 3);
/// The spots in front of a venue are found within this distance (m) of its door.
const SAME_VENUE: f32 = 8.0;
/// People in one group.
pub const GROUP: u8 = 4;

pub fn is_night(hours: f32) -> bool {
    let h = hours.rem_euclid(24.0);
    h >= NIGHT.0 || h < NIGHT.1
}

/// Share of passers-by who go out at night, how far (m) a pub may be before distance
/// matters, and how much more a door draws per person already there.
const OUTINGS: f64 = 0.6;
const PUB_RANGE: f32 = 60.0;
const COMPANY: f32 = 3.0;
/// People appear as guests of a pub this near (m).
const PUB_NEAR: f32 = 30.0;

/// The pub (or the group in front of one) a passer-by at `from` goes to, if they go out.
pub fn outing(c: &mut Crowd, from: [f32; 2], party: u8) -> Option<usize> {
    let open = busy(Kind::PubDoor, c.places.hours).unwrap_or(0.0);
    if open <= 0.0 {
        return None;
    }
    let pubs: Vec<(usize, f32)> = (0..c.places.list.len())
        .filter(|&k| is_venue(c.places.list[k].kind) && !c.places.list[k].queue_full())
        .filter(|&k| c.places.weight(k) > 0.0 && c.places.room(k))
        .filter(|&k| c.places.list[k].kind != Kind::PubDoor || room(c, k, party))
        .map(|k| {
            let p = &c.places.list[k];
            let d = (p.spot[0] - from[0]).hypot(p.spot[1] - from[1]) / PUB_RANGE;
            let there = p.users as f32 + c.places.coming[k] as f32;
            let door = (p.kind == Kind::PubDoor) as u8 as f32;
            (k, (1.0 + door) * (1.0 + COMPANY * there) / (1.0 + d * d))
        })
        .collect();
    if pubs.is_empty() || c.rng.randf() >= OUTINGS * open as f64 {
        return None;
    }
    let k = super::crowd_trip::pick(c, &pubs)?;
    c.places.coming[k] = c.places.coming[k].saturating_add(1);
    Some(k)
}

/// At night person `i`, just put at `at` out of sight, is one of the guests of a pub close
/// by: standing in front of it, or inside if the group is complete.
pub fn appear(c: &mut Crowd, i: usize, at: [f32; 2]) -> bool {
    let open = busy(Kind::PubDoor, c.places.hours).unwrap_or(0.0);
    if open <= 0.0 {
        return false;
    }
    let party = c.walkers[i].party;
    let fits = |k: &usize| match c.places.list[*k].kind {
        Kind::PubDoor => room(c, *k, party) && c.places.weight(*k) > 0.0,
        Kind::Bar | Kind::Club => c.places.room(*k) && c.places.weight(*k) > 0.0,
        _ => false,
    };
    let y = c.walkers[i].ground_y as f32;
    let fits = |k: &usize| fits(k) && !c.places.roads.blocked(at, c.places.list[*k].spot, y);
    // The group in front rather than the room behind it, and the nearest one.
    let order = |k: &usize| {
        let p = &c.places.list[*k];
        let inside = p.kind != Kind::PubDoor;
        (p.spot[0] - at[0]).hypot(p.spot[1] - at[1]) + if inside { PUB_NEAR } else { 0.0 }
    };
    let Some(k) = c
        .places
        .near(at, PUB_NEAR)
        .filter(fits)
        .min_by(|a, b| order(a).total_cmp(&order(b)))
    else {
        return false;
    };
    if c.rng.randf() >= OUTINGS * open as f64 || !super::crowd_visits::book(c, i, k, true) {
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
    if c.places.list[k].kind == Kind::Club {
        super::crowd_venue::already_there(c, i, k, !c.places.list[k].queue_full());
    }
    true
}

/// How the evening goes on for person `i` after the first stop `k`: in and out of the same
/// venue a few times (in the order they go there).
pub fn rounds(c: &mut Crowd, k: usize) -> Vec<usize> {
    let p = &c.places.list[k];
    // Nobody queues again and again: a club is visited once.
    let (outside, at) = (p.kind == Kind::PubDoor, p.spot);
    let near = |c: &Crowd, wanted: Kind| {
        let mut all: Vec<usize> = c.places.near(at, SAME_VENUE).collect();
        all.sort_unstable();
        all.into_iter().find(|&o| c.places.list[o].kind == wanted)
    };
    let (Some(bar), Some(door)) = (near(c, Kind::Bar), near(c, Kind::PubDoor)) else {
        return Vec::new();
    };
    let n = c.rng.randi_range(ROUNDS.0, ROUNDS.1);
    (0..n)
        .map(|j| if (j % 2 == 0) == outside { bar } else { door })
        .collect()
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
        let at_bar = w
            .visit
            .as_ref()
            .is_some_and(|v| v.phase == Phase::Stay && is_venue(c.places.list[v.place].kind));
        wait_inside(c, i);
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

/// Whoever is about to leave a venue lets the people crowding at its door pass first.
fn wait_inside(c: &mut Crowd, i: usize) {
    let Some(v) = c.walkers[i].visit.as_ref() else {
        return;
    };
    let kind = c.places.list[v.place].kind;
    let leaving = v.phase == Phase::Stay && v.left < STEP && v.stage == Stage::Plain;
    if !leaving || !matches!(kind, Kind::Bar | Kind::Club) {
        return;
    }
    let after = super::crowd_chat::around(c, v.spot, DOORWAY) + c.walkers[i].party as usize;
    // Those who come out in the same moment, before them, and those about to go in.
    let also = |(j, w): &(usize, &super::crowd_person::Walker)| {
        let same = w
            .visit
            .as_ref()
            .filter(|o| o.place == v.place && w.follow.is_none());
        same.is_some_and(|o| match o.phase {
            Phase::Stay => *j < i && o.left < STEP && o.stage == Stage::Plain,
            _ => (w.pos[0] - v.spot[0]).hypot(w.pos[1] - v.spot[1]) >= DOORWAY,
        })
    };
    let with_us: usize = (c.walkers.iter().enumerate())
        .filter(also)
        .map(|(_, w)| w.party as usize)
        .sum();
    if after + with_us > MOST_AT_DOOR
        && c.rng.randf() >= PUSHES_OUT
        && let Some(v) = c.walkers[i].visit.as_mut()
    {
        v.left = LOOK_AGAIN;
    }
}

/// Whether person `i` walks unsteadily right now (shown as [`Act::Drunk`]).
pub fn shows(c: &Crowd, i: usize) -> bool {
    let w = &c.walkers[i];
    w.mood.drunk > 0.0 && w.react.act == Act::None && w.visit.is_none() && w.moving
}

/// Whether person `i` stands in front of a venue with a cigarette ([`Act::Smoke`]).
pub fn smokes(c: &Crowd, i: usize) -> bool {
    let w = &c.walkers[i];
    let there = |v: &super::crowd_visits::Visit| {
        v.phase == Phase::Stay && c.places.list[v.place].kind == Kind::PubDoor
    };
    w.react.act == Act::None && unit(w.id, 63) < SMOKERS && w.visit.as_ref().is_some_and(there)
}

#[cfg(test)]
#[path = "crowd_night_tests.rs"]
mod tests;
