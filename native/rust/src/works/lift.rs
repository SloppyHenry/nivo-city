//! One hoist with stops at any height. Where it is follows from the last ride and its age alone.

/// A gate takes this long to sink or rise (s).
pub const GATE_S: f64 = 1.2;
/// The gate stays open at least this long before the next ride (s).
pub const REST_S: f64 = 2.5;
const SPEED: f64 = 7.0;
const ACCEL: f64 = 2.5;

/// What one sees: height of the cabin and how far the gates at both ends are open.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Pose {
    pub y: f64,
    pub gate_from: f64,
    pub gate_to: f64,
    /// Standing with an open gate.
    pub there: bool,
}

/// Seconds of the way alone.
pub fn way_seconds(way: f64) -> f64 {
    let way = way.abs();
    let ramp = SPEED * SPEED / ACCEL;
    if way < ramp {
        2.0 * (way / ACCEL).sqrt()
    } else {
        way / SPEED + SPEED / ACCEL
    }
}

/// Metres covered after `t` seconds of a way.
fn covered(way: f64, t: f64) -> f64 {
    let total = way_seconds(way);
    let t = t.clamp(0.0, total);
    let ramp = (total * 0.5).min(SPEED / ACCEL);
    let head = |s: f64| 0.5 * ACCEL * s * s;
    if t < ramp {
        head(t)
    } else if t <= total - ramp {
        head(ramp) + ACCEL * ramp * (t - ramp)
    } else {
        way - head(total - t)
    }
}

/// The hoist `t` seconds after it was sent from height `from` to `to`.
pub fn pose(from: f64, to: f64, t: f64) -> Pose {
    let t = if t.is_finite() { t.max(0.0) } else { 1.0e9 };
    let way = to - from;
    if way == 0.0 {
        return Pose {
            y: to,
            gate_from: 1.0,
            gate_to: 1.0,
            there: true,
        };
    }
    let ride = way_seconds(way);
    let done = GATE_S + ride;
    Pose {
        y: from + way.signum() * covered(way.abs(), t - GATE_S),
        gate_from: (1.0 - t / GATE_S).clamp(0.0, 1.0),
        gate_to: ((t - done) / GATE_S).clamp(0.0, 1.0),
        there: t >= done + GATE_S,
    }
}

#[derive(Clone, Debug)]
pub struct Lift {
    pub stops: Vec<f64>,
    pub from: usize,
    pub to: usize,
    pub t: f64,
    waiting: Vec<usize>,
}

impl Lift {
    pub fn new(stops: Vec<f64>) -> Lift {
        Lift {
            stops,
            from: 0,
            to: 0,
            t: 0.0,
            waiting: Vec::new(),
        }
    }

    pub fn pose(&self) -> Pose {
        pose(self.stops[self.from], self.stops[self.to], self.t)
    }

    fn ready(&self) -> bool {
        let p = self.pose();
        p.there
            && (self.from == self.to
                || self.t
                    >= 2.0 * GATE_S
                        + REST_S
                        + way_seconds(self.stops[self.to] - self.stops[self.from]))
    }

    /// Someone wants the cabin at `stop`; false if there is no such stop.
    pub fn call(&mut self, stop: usize) -> bool {
        if stop >= self.stops.len() {
            return false;
        }
        let last = self.waiting.last().copied().unwrap_or(self.to);
        if last != stop && !self.waiting.contains(&stop) {
            self.waiting.push(stop);
        }
        true
    }

    /// Returns whether a ride began.
    pub fn step(&mut self, dt: f64) -> bool {
        self.t = (self.t + dt.max(0.0)).min(1.0e6);
        if self.waiting.is_empty() || !self.ready() {
            return false;
        }
        let next = self.waiting.remove(0);
        if next == self.to {
            return false;
        }
        self.from = self.to;
        self.to = next;
        self.t = 0.0;
        true
    }
}
