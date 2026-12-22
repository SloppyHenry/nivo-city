//! Passers-by on an errand: each comes out of a door (or gets off at a stop), has one to
//! three things to do nearby (a shop, a café, a bench, a poster …, near ones more likely)
//! and finally goes into a building or home. After a while inside they come out again
//! with a new errand. So nobody wanders aimlessly; turning at random at a junction is
//! left for a city without places.

use super::crowd::{Crowd, State};
use super::crowd_crowding::damp_at;
use super::crowd_night;
use super::crowd_places::{Kind, Pose, rule};
use super::crowd_traits::{self, Tempo};
use super::crowd_visits::{self, Phase};

/// Distance (m) at which errands start to feel far, and the same for the way home.
const ERRAND_RANGE: f32 = 70.0;
const END_RANGE: f32 = 90.0;
/// Close enough (m) to the sidewalk node of a place to step in.
const AT_NODE: f32 = 1.5;
/// Time (s) inside at the end of an errand, and when reappearing out of a door.
const INSIDE: (f64, f64) = (40.0, 150.0);
const EMERGE: (f64, f64) = (0.5, 3.0);
/// Doors and stops this far (m) from a start node are used to appear at.
const DOOR_RANGE: f32 = 25.0;
/// Rush hours: in the morning people come out of homes and off the bus and go straight to
/// work, in the evening the other way round. This share of passers-by takes part.
const MORNING: (f32, f32) = (6.5, 9.5);
const EVENING: (f32, f32) = (16.5, 19.0);
const COMMUTERS: f64 = 0.65;

/// Where commuters come from and go to at `hours`; `None` outside the rush hours.
pub fn commute(hours: f32) -> Option<(Kind, Kind)> {
    let within = |r: (f32, f32)| (r.0..r.1).contains(&hours);
    match () {
        _ if within(MORNING) => Some((Kind::Home, Kind::Building)),
        _ if within(EVENING) => Some((Kind::Building, Kind::Home)),
        _ => None,
    }
}

/// Places still to go to (the next one last) and whether the person is at it now.
#[derive(Clone, Debug, Default)]
pub struct Trip {
    pub legs: Vec<usize>,
    pub at: bool,
}

fn dist(a: [f32; 2], b: [f32; 2]) -> f32 {
    ((a[0] - b[0]).powi(2) + (a[1] - b[1]).powi(2)).sqrt()
}

/// How much person `tempo` likes an errand of `kind`.
fn taste(kind: Kind, tempo: Tempo) -> f32 {
    let lounge = matches!(
        kind,
        Kind::Bench | Kind::Table | Kind::Sight | Kind::Play | Kind::Poster | Kind::Fountain
    );
    match (tempo, lounge) {
        (Tempo::Hurried, true) => 0.1,
        (Tempo::Stroller, true) => 2.2,
        (Tempo::Stroller, false) => 1.0,
        _ => 1.0,
    }
}

/// Weighted pick among `opts`; `None` if empty.
pub(super) fn pick(c: &mut Crowd, opts: &[(usize, f32)]) -> Option<usize> {
    let total: f32 = opts.iter().map(|o| o.1).sum();
    if total <= 0.0 {
        return None;
    }
    let mut r = c.rng.randf() as f32 * total;
    opts.iter()
        .find(|o| {
            r -= o.1;
            r <= 0.0
        })
        .or(opts.last())
        .map(|o| o.0)
}

/// An errand place near `from` with room (counted as coming at once), not in `skip`.
pub(super) fn errand(c: &mut Crowd, from: [f32; 2], tempo: Tempo, skip: &[usize]) -> Option<usize> {
    let opts: Vec<(usize, f32)> = (0..c.places.list.len())
        .filter(|k| !skip.contains(k) && c.places.room(*k))
        .filter_map(|k| {
            let p = &c.places.list[k];
            let w = c.places.weight(k) * taste(p.kind, tempo);
            let d = dist(p.spot, from) / ERRAND_RANGE;
            (w > 0.0).then(|| (k, w * damp_at(&c.crowding, p.spot) / (1.0 + d * d)))
        })
        .collect();
    let k = pick(c, &opts)?;
    c.places.coming[k] = c.places.coming[k].saturating_add(1);
    Some(k)
}

/// A building or home near `from` to go into at the end; only of kind `only` if given.
fn end(c: &mut Crowd, from: [f32; 2], only: Option<Kind>) -> Option<usize> {
    let opts: Vec<(usize, f32)> = (0..c.places.list.len())
        .filter(|&k| is_end(c.places.list[k].kind))
        .filter(|&k| only.is_none_or(|o| c.places.list[k].kind == o))
        .map(|k| {
            let d = dist(c.places.list[k].spot, from) / END_RANGE;
            (k, 1.0 / (1.0 + d * d))
        })
        .collect();
    pick(c, &opts)
}

/// A new errand for person `i`; `None` in a city without places.
pub fn plan(c: &mut Crowd, i: usize) -> Option<Trip> {
    if let Some((_, to)) = commute(c.places.hours).filter(|_| c.rng.randf() < COMMUTERS)
        && let Some(k) = end(c, c.walkers[i].pos, Some(to))
    {
        return Some(Trip {
            legs: vec![k],
            at: false,
        });
    }
    let t = crowd_traits::of(c.walkers[i].id);
    let most = match t.tempo {
        Tempo::Hurried => 1,
        Tempo::Normal => 2,
        Tempo::Stroller => 3,
    };
    let n = 1 + (c.rng.randf() * most as f64) as usize;
    let mut at = c.walkers[i].pos;
    let mut legs = Vec::new();
    let pub_first = crowd_night::outing(c, at, c.walkers[i].party);
    if let Some(k) = pub_first {
        at = c.places.list[k].spot;
        legs.push(k);
        legs.extend(crowd_night::rounds(c, k));
    }
    for _ in legs.len()..n.min(most) {
        if t.hurried() && c.rng.randf() < 0.5 {
            break; // straight there
        }
        let Some(k) = errand(c, at, t.tempo, &legs) else {
            break;
        };
        at = c.places.list[k].spot;
        legs.push(k);
    }
    if let Some(k) = end(c, at, None) {
        legs.push(k);
    }
    if legs.is_empty() {
        return None;
    }
    legs.reverse();
    Some(Trip { legs, at: false })
}

/// Whether passer-by `i` is on the way to a place of their errand.
pub fn heading(c: &Crowd, i: usize) -> bool {
    c.walkers[i]
        .trip
        .as_ref()
        .is_some_and(|t| !t.legs.is_empty())
}

fn aim(c: &mut Crowd, i: usize) {
    let node = c.walkers[i]
        .trip
        .as_ref()
        .and_then(|t| t.legs.last())
        .map_or(-1, |&k| c.places.list[k].node);
    let w = &mut c.walkers[i];
    if w.goal != node {
        w.goal = node;
        w.route.clear();
    }
}

/// At the node of `k`: step in, or take another place of the same kind, or skip it.
fn arrive(c: &mut Crowd, i: usize, k: usize) {
    let end = matches!(c.places.list[k].kind, Kind::Building | Kind::Home);
    if crowd_visits::book(c, i, k, end) {
        if end {
            let left = c.rng.randf_range(INSIDE.0, INSIDE.1) as f32;
            if let Some(v) = c.walkers[i].visit.as_mut() {
                v.left = left;
            }
        }
        return;
    }
    let (kind, at) = (c.places.list[k].kind, c.walkers[i].pos);
    let tempo = crowd_traits::of(c.walkers[i].id).tempo;
    let other = (0..c.places.list.len())
        .filter(|&o| o != k && c.places.list[o].kind == kind && c.places.room(o))
        .min_by(|&a, &b| {
            let d = |o: usize| dist(c.places.list[o].spot, at);
            d(a).total_cmp(&d(b))
        })
        .filter(|&o| dist(c.places.list[o].spot, at) < ERRAND_RANGE * taste(kind, tempo));
    let trip = c.walkers[i].trip.as_mut().unwrap();
    trip.legs.pop();
    if let Some(o) = other {
        trip.legs.push(o);
        c.places.coming[o] = c.places.coming[o].saturating_add(1);
    }
    aim(c, i);
}

/// One step of all passers-by on an errand; runs after the day plans.
pub fn step(c: &mut Crowd, run: &[bool]) {
    for (i, &go) in run.iter().enumerate().take(c.walkers.len()) {
        let w = &c.walkers[i];
        if !go || w.parked || w.follow.is_some() || w.resident.is_some() || w.stop.is_some() {
            continue;
        }
        if w.trip.is_none() {
            let trip = plan(c, i);
            c.walkers[i].trip = trip;
            aim(c, i);
            continue;
        }
        let trip = c.walkers[i].trip.as_ref().unwrap();
        let Some(&k) = trip.legs.last() else {
            c.walkers[i].trip = None;
            continue;
        };
        let at = trip.at;
        match c.walkers[i].visit.as_ref().map(|v| v.place) {
            Some(p) if p == k => c.walkers[i].trip.as_mut().unwrap().at = true,
            Some(_) => {}
            None if at => {
                let t = c.walkers[i].trip.as_mut().unwrap();
                t.legs.pop();
                t.at = false;
                aim(c, i);
            }
            None => {
                aim(c, i);
                let w = &c.walkers[i];
                let n = c.graph.nodes[c.places.list[k].node as usize];
                if w.state == State::Walk && dist(n, w.pos) <= AT_NODE {
                    arrive(c, i, k);
                }
            }
        }
    }
}

/// Person `i` was just put at `start` (out of sight): they step out of a door nearby,
/// or stand at a stop as if just off the bus.
pub fn emerge(c: &mut Crowd, i: usize, start: i32) {
    let at = c.graph.nodes[start as usize];
    if crowd_night::appear(c, i, at) {
        return;
    }
    let from = commute(c.places.hours).map(|r| r.0);
    let y = c.walkers[i].ground_y as f32;
    let door = c
        .places
        .near(at, DOOR_RANGE)
        .filter(|&k| {
            matches!(
                c.places.list[k].kind,
                Kind::Building | Kind::Home | Kind::Stop
            ) && !c.places.roads.blocked(at, c.places.list[k].spot, y)
        })
        .min_by(|&a, &b| {
            // In the rush hours rather out of the doors people leave then, or off the bus.
            let d = |k: usize| {
                let kind = c.places.list[k].kind;
                let fits = kind == Kind::Stop || from.is_none_or(|f| f == kind);
                dist(c.places.list[k].spot, at) + if fits { 0.0 } else { DOOR_RANGE }
            };
            d(a).total_cmp(&d(b))
        });
    let Some(k) = door else {
        return;
    };
    if c.places.list[k].kind == Kind::Stop {
        c.walkers[i].pos = c.places.list[k].spot;
        return;
    }
    if !crowd_visits::book(c, i, k, true) {
        return;
    }
    let left = c.rng.randf_range(EMERGE.0, EMERGE.1) as f32;
    let w = &mut c.walkers[i];
    if let Some(v) = w.visit.as_mut() {
        v.phase = Phase::Stay;
        v.left = left;
        v.pose = Pose::Inside;
        w.pos = v.spot;
        w.moving = false;
    }
}

/// Whether `kind` is something people step into at the end of an errand.
pub fn is_end(kind: Kind) -> bool {
    rule(kind).pose == Pose::Inside && matches!(kind, Kind::Building | Kind::Home)
}

#[cfg(test)]
#[path = "crowd_trip_tests.rs"]
mod tests;
