//! Places inside a car: whoever rides keeps the place relative to the car.

use super::doc::{Doc, Service};
use super::route::{Route, Spot};
use super::timetable::{Timetable, Train};

/// Room inside a car around its middle: half width, half length, height above the rail.
const HALF: [f64; 2] = [1.3, 7.5];
const HEIGHT: [f64; 2] = [0.6, 3.2];

/// Pose of a car: middle on the rail top and its axes.
pub struct Pose {
    pub at: [f64; 3],
    right: [f64; 3],
    up: [f64; 3],
    ahead: [f64; 3],
}

fn dot(a: [f64; 3], b: [f64; 3]) -> f64 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}

impl Pose {
    pub fn new([a, b]: [Spot; 2]) -> Self {
        let d = [b.x - a.x, b.y - a.y, b.z - a.z];
        let ahead = d.map(|v| v / dot(d, d).sqrt());
        let flat = ahead[0].hypot(ahead[2]);
        let right = [-ahead[2] / flat, 0.0, ahead[0] / flat];
        let up = [
            -ahead[1] * ahead[0] / flat,
            flat,
            -ahead[1] * ahead[2] / flat,
        ];
        Self {
            at: [0.5 * (a.x + b.x), 0.5 * (a.y + b.y), 0.5 * (a.z + b.z)],
            right,
            up,
            ahead,
        }
    }

    /// World point `p` seen from the car (x right, y up, -z ahead).
    pub fn local(&self, p: [f64; 3]) -> [f64; 3] {
        let d = [p[0] - self.at[0], p[1] - self.at[1], p[2] - self.at[2]];
        [dot(d, self.right), dot(d, self.up), -dot(d, self.ahead)]
    }

    pub fn world(&self, l: [f64; 3]) -> [f64; 3] {
        [0, 1, 2]
            .map(|k| self.at[k] + l[0] * self.right[k] + l[1] * self.up[k] - l[2] * self.ahead[k])
    }

    /// `rotation.y` and `rotation.x` of the car's model.
    pub fn angles(&self) -> [f64; 2] {
        let a = self.ahead;
        [
            -a[2].atan2(a[0]) - std::f64::consts::FRAC_PI_2,
            a[1].atan2(a[0].hypot(a[2])),
        ]
    }
}

/// Car of train `q` in which world point `p` lies, with the place inside.
pub fn aboard(t: &Timetable, q: &Train, p: [f64; 3]) -> Option<(u32, [f64; 3])> {
    (0..t.cars()).find_map(|n| {
        let l = Pose::new(t.car(q, n)).local(p);
        let inside =
            l[0].abs() < HALF[0] && l[2].abs() < HALF[1] && l[1] > HEIGHT[0] && l[1] < HEIGHT[1];
        inside.then_some((n, l))
    })
}

/// A platform where trains of a line leave: station, its side (1 right of the axis, -1 left)
/// and the last station they go to.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Call {
    pub station: u32,
    pub side: f64,
    pub to: u32,
    /// Stop of the line and direction of the trains that leave here.
    pub stop: usize,
    pub forward: bool,
}

/// Where one gets on, for every stop and direction of the line `s`.
pub fn calls(doc: &Doc, s: &Service) -> Vec<Call> {
    let Ok(route) = Route::new(doc, s) else {
        return Vec::new();
    };
    let last = s.stops.len() - 1;
    let ways = [(true, s.stops[last], last), (false, s.stops[0], 0)];
    let one = |k: usize, (forward, to, end): (bool, u32, usize)| {
        let hall = doc.halls.iter().find(|h| h.station.id == s.stops[k])?;
        let (h, at) = (&hall.station, route.spot(route.stops[k], forward));
        let across = (at.z - h.z) * h.h.cos() - (at.x - h.x) * h.h.sin();
        let call = Call {
            station: h.id,
            side: across.signum(),
            to,
            stop: k,
            forward,
        };
        (k != end).then_some(call)
    };
    let all = (0..s.stops.len()).flat_map(|k| ways.map(|w| one(k, w)));
    all.flatten().collect()
}
