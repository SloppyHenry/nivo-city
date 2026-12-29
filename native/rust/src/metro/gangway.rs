//! The way from car to car: through the bellows into the neighbour, also in a bend.

use super::aboard::Pose;
use super::timetable::{CAR, Timetable, Train};

/// The coupling is this far from the middle of a car (m).
pub const COUPLING: f64 = 0.5 * CAR;
/// From here on (m from the middle of the car) one is led towards the opening.
const LEAD: f64 = 6.1;
/// How far from the middle a figure can stand in the car and in the opening (m).
const ROOM: f64 = 0.8;
const OPENING: f64 = 0.3;
/// Without a neighbour one gets no further than this (m).
const END: f64 = 6.85;

/// Where somebody at `l` in car `n` really is: led through the bellows, and in the next car
/// once past the coupling. Places are seen from the car (x right, y up, -z ahead).
pub fn cross(t: &Timetable, q: &Train, n: u32, l: [f64; 3]) -> (u32, [f64; 3]) {
    let d = l[2].abs();
    if d <= LEAD {
        return (n, l);
    }
    let way = l[2].signum();
    let next = if way < 0.0 {
        Some(n + 1).filter(|m| *m < t.cars())
    } else {
        n.checked_sub(1)
    };
    let Some(m) = next else {
        return (n, [l[0], l[1], way * d.min(END)]);
    };
    let (own, other) = (Pose::new(t.car(q, n)), Pose::new(t.car(q, m)));
    let off = own.local(other.world([0.0, l[1], -way * COUPLING]))[0];
    // At the coupling one fits through both openings, further in only the own one counts.
    let share = ((d - LEAD) / (COUPLING - LEAD)).min(1.0);
    let edge = |s: f64| s * (ROOM + (OPENING - ROOM) * share);
    let mut low = edge(-1.0) + (off.max(0.0)) * share;
    let mut high = edge(1.0) + (off.min(0.0)) * share;
    if low > high {
        (low, high) = (0.5 * (low + high), 0.5 * (low + high));
    }
    let at = [l[0].clamp(low, high), l[1], l[2]];
    if d < COUPLING {
        return (n, at);
    }
    let there = other.local(own.world(at));
    let z = -way * there[2].abs().min(COUPLING - 0.01);
    (m, [there[0], l[1], z])
}
