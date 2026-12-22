//! Rare events in the street around the players ([`Planner`]): a busker with a circle of
//! listeners, a breakdown with hazard lights, a quarrel after a fender bender, a runaway
//! dog, somebody waving for a ride. Planned by time of day, place and budget near the
//! players, scenes never close together. People walking by take the parts
//! ([`super::street_cast`]); what concerns cars goes to [`Planner::outbox`] for the traffic
//! (`TrafficSimNative.street_event`), which answers with the car ([`car_found`]). Each event
//! is also a small job for a player ([`super::wishes`]).

use super::crowd::Crowd;
use super::crowd_places::Pose;
use super::crowd_react::Act;
use super::crowd_social::norm;
use super::lost_dog::{self, LostDog};
use super::stimulus::Cause;
pub use super::street_kind::Kind;
use super::street_kind::SCENES;
use super::{passengers, street_cast as cast};

#[derive(Clone, Debug)]
pub struct Event {
    pub id: u32,
    pub kind: Kind,
    pub at: [f32; 2],
    /// Time (s) still to last, and since it began.
    pub left: f32,
    pub age: f32,
    /// People taking part (walker indices), the main one first.
    pub cast: Vec<usize>,
    /// Where the car of a breakdown or quarrel stands.
    pub car: Option<[f32; 2]>,
    pub dog: Option<LostDog>,
    /// Place a passenger wants to go to.
    pub goal: Option<usize>,
    /// Time (s) a car has been standing next to the passenger.
    pub hold: f32,
}

/// Looks for a new event this often (s): scenes and people wanting a ride.
const EVERY: f32 = 15.0;
/// Chance per look that something starts, while the budget allows.
const CHANCE: f64 = 0.25;
/// At most this many scenes, and rides, within [`NEAR_PLAYER`] m of players at once.
const BUDGET: usize = 2;
const NEAR_PLAYER: f32 = 140.0;
/// A new scene keeps this far (m) from the others.
const APART: f32 = 90.0;
/// Two people quarrelling: found this close (m), standing this far (m) from the middle.
const RIVAL: f32 = 16.0;
const QUARREL_HALF: f32 = 0.6;
/// The traffic answers within this time (s), otherwise there is no car.
const CAR_WAIT: f32 = 3.0;

#[derive(Default, Clone, Debug)]
pub struct Planner {
    pub list: Vec<Event>,
    wait: f32,
    next: u32,
    /// Events for the traffic since last asked: event id, kind, place, seconds (0 = over).
    pub outbox: Vec<(u32, Kind, [f32; 2], f32)>,
}

pub fn dist(a: [f32; 2], b: [f32; 2]) -> f32 {
    (a[0] - b[0]).hypot(a[1] - b[1])
}

fn toward(a: [f32; 2], b: [f32; 2]) -> [f32; 2] {
    norm([b[0] - a[0], b[1] - a[1]])
}

/// One step: events go on and end; now and then a new one starts.
pub fn step(c: &mut Crowd, dt: f32) {
    let mut p = std::mem::take(&mut c.events);
    for e in &mut p.list {
        e.left -= dt;
        e.age += dt;
        if !e.cast.iter().all(|&i| cast::alive(c, i)) {
            e.left = 0.0;
        } else {
            play(c, e, dt);
        }
        if e.left <= 0.0 {
            finish(c, e, &mut p.outbox);
        }
    }
    p.list.retain(|e| e.left > 0.0);
    p.wait -= dt;
    if p.wait <= 0.0 && !c.regards.players.is_empty() {
        p.wait = EVERY;
        plan(c, &mut p, false);
        plan(c, &mut p, true);
    }
    c.events = p;
}

/// What the people of `e` show, and what others notice of it.
fn play(c: &mut Crowd, e: &mut Event, dt: f32) {
    let i = e.cast[0];
    let ready = e.cast.iter().all(|&k| cast::ready(c, k));
    if e.kind.car() && e.car.is_none() && e.age > CAR_WAIT {
        e.left = 0.0;
        return;
    }
    let car = e.car.map(|p| toward(e.at, p));
    match e.kind {
        Kind::Busker if ready => {
            cast::show(c, i, Act::Play, Pose::Stand, None);
            c.senses.stimuli.add(Cause::Busker, e.at, 1.0, -1);
        }
        Kind::Breakdown => cast::show(c, i, Act::Hail, Pose::Stand, car),
        Kind::Quarrel if ready => {
            for (k, &j) in e.cast.iter().enumerate() {
                // They take turns shaking a fist at each other.
                let turn = (e.age * 0.3 + k as f32 * 0.5).fract() < 0.6;
                let act = if turn { Act::Shout } else { Act::None };
                cast::show(c, j, act, Pose::Talk, None);
            }
            c.senses.stimuli.add(Cause::Crash, e.at, 0.6, -1);
        }
        Kind::LostDog => lost_dog::step(c, e, dt),
        Kind::Passenger | Kind::MissedBus => passengers::wait(c, e, dt),
        _ => {}
    }
}

fn finish(c: &mut Crowd, e: &mut Event, outbox: &mut Vec<(u32, Kind, [f32; 2], f32)>) {
    if e.dog.is_some() {
        lost_dog::home(c, e.cast.first().copied());
    }
    e.cast.iter().for_each(|&i| cast::release(c, i));
    if let Some(at) = e.car {
        outbox.push((e.id, e.kind, at, 0.0));
    }
}

/// The traffic's answer: the car of event `id` stands at `at`, or there is none.
pub fn car_found(c: &mut Crowd, id: u32, at: Option<[f32; 2]>) {
    if let Some(e) = c.events.list.iter_mut().find(|e| e.id == id) {
        match at {
            Some(_) => e.car = at,
            None => e.left = 0.0,
        }
    }
}

/// A kind by weight at this hour.
fn roll(c: &mut Crowd, kinds: &[Kind]) -> Kind {
    let weights: Vec<f32> = kinds.iter().map(|k| k.weight(c.places.hours)).collect();
    let mut at = c.rng.randf() as f32 * weights.iter().sum::<f32>();
    for (k, w) in kinds.iter().zip(&weights) {
        if at < *w {
            return *k;
        }
        at -= w;
    }
    kinds[kinds.len() - 1]
}

/// Maybe a new scene, or with `ride` somebody who wants to be driven.
fn plan(c: &mut Crowd, p: &mut Planner, ride: bool) {
    let players: Vec<[f32; 2]> = c.regards.players.iter().map(|(at, _)| *at).collect();
    let near = |e: &&Event| players.iter().any(|&q| dist(q, e.at) < NEAR_PLAYER);
    let same = p.list.iter().filter(|e| e.kind.ride() == ride);
    if same.filter(near).count() >= BUDGET || c.rng.randf() > CHANCE {
        return;
    }
    let who = players[c.rng.randi_range(0, players.len() as i32 - 1) as usize];
    let kind = if ride {
        roll(c, &[Kind::Passenger, Kind::MissedBus])
    } else {
        roll(c, &SCENES)
    };
    let others: Vec<[f32; 2]> = p
        .list
        .iter()
        .filter(|e| !e.kind.ride())
        .map(|e| e.at)
        .collect();
    let clear = move |c: &Crowd, i: usize| {
        ride || others
            .iter()
            .all(|&o| dist(o, c.walkers[i].pos) >= APART + 5.0)
    };
    begin(c, p, kind, who, clear);
}

/// Starts an event of `kind` near `who` with somebody `clear` takes; false if nobody fits.
pub fn begin(
    c: &mut Crowd,
    p: &mut Planner,
    kind: Kind,
    who: [f32; 2],
    clear: impl Fn(&Crowd, usize) -> bool,
) -> bool {
    let fits = |c: &Crowd, i: usize| {
        clear(c, i)
            && match kind {
                Kind::LostDog => c.walkers[i].dog.as_ref().is_some_and(|d| d.placed),
                Kind::Passenger => passengers::goal(c, i).is_some(),
                Kind::MissedBus => passengers::goal(c, i).is_some() && passengers::at_stop(c, i),
                _ => c.walkers[i].dog.is_none(),
            }
    };
    let Some(i) = cast::pick(c, who, fits) else {
        return false;
    };
    let (a, b) = kind.lasts();
    p.next = p.next.wrapping_add(1).max(1);
    let mut e = Event {
        id: p.next,
        kind,
        at: c.walkers[i].pos,
        left: c.rng.randf_range(a, b) as f32,
        age: 0.0,
        cast: vec![i],
        car: None,
        dog: None,
        goal: passengers::goal(c, i).filter(|_| kind.ride()),
        hold: 0.0,
    };
    if !stage(c, &mut e) {
        return false;
    }
    if kind.car() {
        p.outbox.push((e.id, kind, e.at, e.left));
    }
    p.list.push(e);
    true
}

/// Puts the people of `e` in place; false if somebody is missing.
fn stage(c: &mut Crowd, e: &mut Event) -> bool {
    let i = e.cast[0];
    let out = if e.kind == Kind::Busker { 1.3 } else { -0.9 };
    let (spot, house) = cast::beside(c, i, out);
    let street = [-house[0], -house[1]];
    e.at = spot;
    match e.kind {
        Kind::Busker => cast::place(c, i, spot, street, Act::Play),
        Kind::Quarrel => {
            let Some(j) = rival(c, i) else {
                return false;
            };
            let h = c.walkers[i].heading;
            for (k, sign) in [(i, -1.0f32), (j, 1.0)] {
                let half = QUARREL_HALF * sign;
                let at = [spot[0] + h[0] * half, spot[1] + h[1] * half];
                cast::place(c, k, at, [-h[0] * sign, -h[1] * sign], Act::Shout);
            }
            e.cast.push(j);
        }
        Kind::LostDog => {
            let Some(dog) = lost_dog::run_off(c, i) else {
                return false;
            };
            e.dog = Some(dog);
            cast::place(c, i, spot, street, Act::Hail);
        }
        _ => cast::place(c, i, spot, street, Act::Hail),
    }
    true
}

/// The nearest other person near `i` who fits as the opponent.
fn rival(c: &Crowd, i: usize) -> Option<usize> {
    let at = c.walkers[i].pos;
    (0..c.walkers.len())
        .filter(|&j| j != i && c.walkers[j].dog.is_none() && cast::fits(c, j))
        .map(|j| (j, dist(c.walkers[j].pos, at)))
        .filter(|&(_, d)| d < RIVAL)
        .min_by(|a, b| a.1.total_cmp(&b.1))
        .map(|(j, _)| j)
}

#[cfg(test)]
#[path = "street_events_tests.rs"]
mod tests;
