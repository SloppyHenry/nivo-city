//! Where every train is at a given second. The place follows from the clock and the map
//! alone, so server and all players see the same trains without sending anything.

use super::doc::Service;
use super::motion::Run;
use super::route::{Route, Spot};

/// Length of a car with its coupling in m.
pub const CAR: f64 = 15.0;
/// Shortest stop and shortest stay at the end of the line in s.
const STOP: f64 = 20.0;
const TURN: f64 = 40.0;
/// The doors open this long after stopping, move this long and warn before closing (s).
const WAIT: f64 = 1.0;
const MOVE: f64 = 1.0;
const WARN: f64 = 3.0;
/// Distance of the bogies from the middle of a car in m.
const BOGIE: f64 = 5.0;
/// Least room between two trains in m.
const ROOM: f64 = 15.0;

enum Kind {
    Stop(usize),
    Run(Run),
}

struct Phase {
    from: f64,
    len: f64,
    forward: bool,
    kind: Kind,
}

/// State of one train.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Train {
    /// Middle of the train on the route.
    pub s: f64,
    pub forward: bool,
    /// Speed in m/s.
    pub v: f64,
    /// Doors: 0 closed, 1 open.
    pub door: f64,
    pub warn: bool,
    pub stop: Option<usize>,
    /// Stop it stands at or runs to.
    pub next: usize,
    /// Seconds until it leaves or arrives.
    pub left: f64,
}

pub struct Timetable {
    pub route: Route,
    phases: Vec<Phase>,
    /// Seconds for a full round.
    pub round: f64,
    pub trains: usize,
    headway: f64,
    cars: u32,
}

impl Timetable {
    pub fn new(route: Route, service: &Service) -> Self {
        let last = route.stops.len() - 1;
        let there = (0..last).map(|i| (i, i + 1));
        let back = (0..last).rev().map(|i| (i + 1, i));
        let mut phases = Vec::new();
        let mut t = 0.0;
        for (a, b) in there.chain(back) {
            let forward = b > a;
            let length = CAR * f64::from(service.cars);
            let run = Run::new(&route, route.stops[a], route.stops[b], length);
            let stay = if a == 0 || a == last { TURN } else { STOP };
            for (len, kind) in [(stay, Kind::Stop(a)), (run.time(), Kind::Run(run))] {
                phases.push(Phase {
                    from: t,
                    len,
                    forward,
                    kind,
                });
                t += len;
            }
        }
        let trains = (t / service.headway).ceil().max(1.0);
        let mut out = Self {
            route,
            phases,
            round: trains * service.headway,
            trains: trains as usize,
            headway: service.headway,
            cars: service.cars,
        };
        out.fill(t);
        out
    }

    /// Spreads the spare time evenly over all stops.
    fn fill(&mut self, used: f64) {
        let more = (self.round - used) / (0.5 * self.phases.len() as f64);
        let mut t = 0.0;
        for p in &mut self.phases {
            if matches!(p.kind, Kind::Stop(_)) {
                p.len += more;
            }
            p.from = t;
            t += p.len;
        }
    }

    /// Train `i` at clock second `time`.
    pub fn train(&self, i: usize, time: f64) -> Train {
        let t = (time + i as f64 * self.headway).rem_euclid(self.round);
        let n = self.phases.partition_point(|p| p.from <= t).max(1) - 1;
        let p = &self.phases[n];
        let (into, left) = (t - p.from, p.from + p.len - t);
        match &p.kind {
            Kind::Stop(at) => Train {
                s: self.route.stops[*at],
                forward: p.forward,
                v: 0.0,
                door: doors(into, left),
                warn: left < WARN + 2.0 * MOVE && left > 2.0 * MOVE,
                stop: Some(*at),
                next: *at,
                left,
            },
            Kind::Run(run) => {
                let (s, v) = run.at(into);
                let next = match self.phases[(n + 1) % self.phases.len()].kind {
                    Kind::Stop(i) => i,
                    Kind::Run(_) => 0,
                };
                Train {
                    s,
                    forward: p.forward,
                    v,
                    door: 0.0,
                    warn: false,
                    stop: None,
                    next,
                    left,
                }
            }
        }
    }

    /// Seconds until a train going `forward` arrives at stop `at`; 0 while one stands there.
    pub fn wait(&self, at: usize, forward: bool, time: f64) -> f64 {
        let stops = self
            .phases
            .iter()
            .filter(|p| p.forward == forward && matches!(p.kind, Kind::Stop(i) if i == at));
        let mut best = f64::INFINITY;
        for p in stops {
            for i in 0..self.trains {
                let t = (time + i as f64 * self.headway).rem_euclid(self.round);
                let since = (t - p.from).rem_euclid(self.round);
                let wait = if since < p.len {
                    0.0
                } else {
                    self.round - since
                };
                best = best.min(wait);
            }
        }
        best
    }

    /// Side of the platform seen along the route: 1 right, -1 left.
    pub fn platform(&self, t: &Train) -> f64 {
        self.route.lane(t.s, t.forward).signum()
    }

    /// Bogies of car `n`; cars keep their order along the route, whatever the direction.
    pub fn car(&self, t: &Train, n: u32) -> [Spot; 2] {
        let middle = CAR * (f64::from(n) - 0.5 * f64::from(self.cars - 1));
        [middle - BOGIE, middle + BOGIE].map(|d| {
            let s = self.route.further(t.s, d, t.forward);
            self.route.spot(s, t.forward)
        })
    }

    pub fn cars(&self) -> u32 {
        self.cars
    }

    /// First place where two trains come too close, None if all is well. The picture repeats
    /// after one headway, so checking that long is enough.
    pub fn conflict(&self) -> Option<f64> {
        let near = CAR * f64::from(self.cars) + ROOM;
        for second in 0..self.headway.ceil() as usize {
            let all: Vec<Train> = (0..self.trains)
                .map(|i| self.train(i, second as f64))
                .collect();
            for (i, a) in all.iter().enumerate() {
                for b in &all[i + 1..] {
                    if (a.s - b.s).abs() < near && self.same_lane(a, b, near) {
                        return Some(0.5 * (a.s + b.s));
                    }
                }
            }
        }
        None
    }

    /// Whether the two trains, `near` or less apart, share a lane or a lane change.
    fn same_lane(&self, a: &Train, b: &Train, near: f64) -> bool {
        let lane = |t: &Train, s: f64| self.route.lane(s, t.forward);
        let half = 0.5 * near;
        let (from, to) = (a.s.min(b.s) - half, a.s.max(b.s) + half);
        (0..=20).any(|i| {
            let s = from + (to - from) * f64::from(i) / 20.0;
            let under = |t: &Train| (s - t.s).abs() <= half;
            under(a) && under(b) && (lane(a, s) - lane(b, s)).abs() < 3.4
        })
    }
}

fn doors(into: f64, left: f64) -> f64 {
    let open = (into - WAIT) / MOVE;
    // Closed one second before leaving.
    let close = (left - MOVE) / MOVE;
    open.min(close).clamp(0.0, 1.0)
}
