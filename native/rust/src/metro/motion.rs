//! A run between two stops: as fast as curves, brakes and passengers on their feet allow.

use super::route::Route;

/// Highest speed in m/s (50 km/h).
pub const FAST: f64 = 14.0;
/// Acceleration and braking in m/s².
pub const PUSH: f64 = 1.0;
/// Acceleration to the side in curves in m/s².
const SIDE: f64 = 1.1;
/// Speed over a lane change in m/s.
const CHANGE: f64 = 7.0;
const STEP: f64 = 1.0;

/// Distance, speed and time from the start of the run.
#[derive(Clone, Copy, Debug)]
struct Mark {
    s: f64,
    v: f64,
    t: f64,
}

pub struct Run {
    from: f64,
    /// 1 along the route, -1 back.
    sign: f64,
    marks: Vec<Mark>,
}

impl Run {
    /// From `from` to `to` for a train of `length`.
    pub fn new(route: &Route, from: f64, to: f64, length: f64) -> Self {
        let sign = if to > from { 1.0 } else { -1.0 };
        let way = (to - from).abs();
        let n = (way / STEP).ceil().max(2.0) as usize;
        let ds = way / n as f64;
        let limits: Vec<f64> = (0..=n)
            .map(|i| limit(route, from + sign * ds * i as f64))
            .collect();
        // The slowest place anywhere under the train counts.
        let reach = (0.5 * length / ds).ceil() as usize;
        let mut v: Vec<f64> = (0..=n)
            .map(|i| {
                let part = &limits[i.saturating_sub(reach)..=(i + reach).min(n)];
                part.iter().copied().fold(FAST, f64::min)
            })
            .collect();
        (v[0], v[n]) = (0.0, 0.0);
        for i in 1..=n {
            v[i] = v[i].min((v[i - 1] * v[i - 1] + 2.0 * PUSH * ds).sqrt());
        }
        for i in (0..n).rev() {
            v[i] = v[i].min((v[i + 1] * v[i + 1] + 2.0 * PUSH * ds).sqrt());
        }
        let mut t = 0.0;
        let mut marks = vec![Mark { s: 0.0, v: 0.0, t }];
        for i in 1..=n {
            t += 2.0 * ds / (v[i - 1] + v[i]);
            let s = ds * i as f64;
            marks.push(Mark { s, v: v[i], t });
        }
        Self { from, sign, marks }
    }

    pub fn time(&self) -> f64 {
        self.marks[self.marks.len() - 1].t
    }

    /// Place on the route and speed after `t` seconds.
    pub fn at(&self, t: f64) -> (f64, f64) {
        let i = self.marks.partition_point(|m| m.t <= t);
        let i = i.clamp(1, self.marks.len() - 1);
        let (a, b) = (&self.marks[i - 1], &self.marks[i]);
        let u = (t - a.t).clamp(0.0, b.t - a.t);
        let push = (b.v - a.v) / (b.t - a.t);
        let s = a.s + a.v * u + 0.5 * push * u * u;
        (self.from + self.sign * s, a.v + push * u)
    }
}

fn limit(route: &Route, s: f64) -> f64 {
    let k = route.bend(s).max(1e-6);
    let v = FAST.min((SIDE / k).sqrt());
    if route.changes_at(s) {
        v.min(CHANGE)
    } else {
        v
    }
}
