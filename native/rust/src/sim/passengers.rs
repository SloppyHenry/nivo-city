//! People who want a ride ([`super::street_events`]): whoever has a long way ahead by their
//! own plan (resident) or errand (passer-by) steps to the kerb and waves; at a bus stop the
//! bus has just left and they are in a hurry. A player's car stopping next to them takes
//! them along to where they were going anyway; they pay by the distance
//! ([`super::wishes`]) and go on with their plan from there.

use super::crowd::Crowd;
use super::crowd_mood::Role;
use super::crowd_places::{Kind as Place, Pose};
use super::crowd_react::Act;
use super::crowd_trip::Trip;
use super::street_events::{Event, Kind, dist};
use super::{street_cast as cast, wishes};

/// A way this long (m), at least and most, is worth a ride.
const WAY: (f32, f32) = (80.0, 1500.0);
/// "At the stop": this near (m).
const STOP_NEAR: f32 = 18.0;
/// A car this near (m) and slower than this (m/s) for this long (s) takes them along.
const DOOR: f32 = 7.5;
pub const STANDS: f32 = 0.8;
const HOLD: f32 = 0.5;
/// Getting out beside the car (m).
const BESIDE: f32 = 1.8;

/// The place person `i` is going to, if it is far enough for a ride.
pub fn goal(c: &Crowd, i: usize) -> Option<usize> {
    let w = &c.walkers[i];
    let k = match (&w.resident, &w.trip) {
        (Some(r), _) => usize::try_from(r.place).ok()?,
        (None, Some(t)) => *t.legs.first()?,
        _ => return None,
    };
    let d = dist(c.places.list.get(k)?.spot, w.pos);
    (WAY.0..WAY.1).contains(&d).then_some(k)
}

/// Whether person `i` is near a bus stop.
pub fn at_stop(c: &Crowd, i: usize) -> bool {
    let at = c.walkers[i].pos;
    c.places
        .near(at, STOP_NEAR)
        .any(|k| c.places.list[k].kind == Place::Stop)
}

/// Waving; a car stopping next to them takes them along.
pub fn wait(c: &mut Crowd, e: &mut Event, dt: f32) {
    let i = e.cast[0];
    cast::show(c, i, Act::Hail, Pose::Stand, None);
    let Some(car) = c.wishes.car_at(c.walkers[i].pos, DOOR, STANDS) else {
        e.hold = 0.0;
        return;
    };
    e.hold += dt;
    let Some(place) = e.goal.filter(|_| e.hold >= HOLD) else {
        return;
    };
    let w = &mut c.walkers[i];
    w.stop = None;
    w.moving = false;
    w.react.act = Act::None;
    w.mood.role = Role::Ride;
    wishes::ride(c, &car, i, place, e.kind == Kind::MissedBus);
    e.cast.clear();
    e.left = 0.0;
}

/// Person `i` gets out of a car at `at` and goes on to place `place`.
pub fn get_out(c: &mut Crowd, i: usize, at: [f32; 2], place: usize) {
    c.walkers[i].mood.role = Role::None;
    let d = |n: &[f32; 2]| dist(*n, at);
    let nodes = &c.graph.nodes;
    let near = (0..nodes.len()).min_by(|&a, &b| d(&nodes[a]).total_cmp(&d(&nodes[b])));
    let Some(node) = near else {
        return;
    };
    let to = super::crowd_social::norm([nodes[node][0] - at[0], nodes[node][1] - at[1]]);
    if !c.reset(i, node as i32) {
        return;
    }
    let out = [at[0] + to[0] * BESIDE, at[1] + to[1] * BESIDE];
    let goal = c.places.list.get(place).map_or(-1, |p| p.node);
    let w = &mut c.walkers[i];
    w.pos = out;
    w.goal = goal;
    w.route.clear();
    if w.resident.is_none() && goal >= 0 {
        w.trip = Some(Trip {
            legs: vec![place],
            at: false,
        });
    }
}
