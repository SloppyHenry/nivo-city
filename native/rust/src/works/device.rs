//! Machines somebody works at a desk: cranes, rakes, pumps, switches. A machine goes from one
//! position to the next; where it is follows from the last move and its age alone.

use serde::Deserialize;

/// A switch without a way takes this long (s).
const SWITCH_S: f64 = 1.0;
/// Metres (or degrees) per second: on the ground, up and down, turning.
const TEMPO: [f64; 3] = [1.6, 1.2, 12.0];

/// The machine in the list of the models; what is only to be seen or heard stands there as well.
#[derive(Clone, Debug, Default, Deserialize)]
pub struct Plan {
    pub name: String,
    /// Desk (or lever) in the model.
    pub at: [f64; 3],
    /// Way from the rest position: x, height, and z or degrees around `achse`.
    #[serde(rename = "stellungen")]
    pub spots: Vec<[f64; 3]>,
    #[serde(default)]
    pub start: usize,
    /// The third number of a position is an angle.
    #[serde(default, rename = "achse")]
    pub axis: Option<[f64; 3]>,
    /// Goes back to the first position by itself after so long (s).
    #[serde(default, rename = "dauer_s")]
    pub lasts: Option<f64>,
    /// Runs only while this machine of the same house is in its first position.
    #[serde(default, rename = "sperre")]
    pub lock: Option<String>,
    /// Puts another machine of the house into a position.
    #[serde(default, rename = "setzt")]
    pub sets: Option<(String, usize)>,
    /// Puts several machines of the house into positions, once all of them stand still.
    #[serde(default, rename = "stellt")]
    pub puts: Vec<(String, usize)>,
    /// Moves another machine on by so many positions, once it stands still.
    #[serde(default, rename = "schiebt")]
    pub pushes: Option<(String, i64)>,
    /// The first position follows the last one, and a turn takes the short way.
    #[serde(default, rename = "rund")]
    pub round: bool,
    /// Metres or degrees per second across, instead of [`TEMPO`].
    #[serde(default)]
    pub tempo: Option<f64>,
    /// Holds the barriers of the nearest gate open.
    #[serde(default, rename = "schranken")]
    pub gates: bool,
    /// Stands in the nacelle of a wind turbine and turns with it.
    #[serde(default, rename = "an_gondel")]
    pub on_nacelle: bool,
}

/// Way from `a` to `b` in the third number of a position, for a round machine the short one.
fn turn(plan: &Plan, a: f64, b: f64) -> f64 {
    if plan.round && plan.axis.is_some() {
        (b - a + 180.0).rem_euclid(360.0) - 180.0
    } else {
        b - a
    }
}

/// Seconds of the three parts of a move: up, across, down.
fn legs(plan: &Plan, a: [f64; 3], b: [f64; 3]) -> ([f64; 3], f64) {
    let across = if plan.axis.is_some() {
        TEMPO[2]
    } else {
        TEMPO[0]
    };
    let across = plan.tempo.unwrap_or(across);
    let along = plan.tempo.unwrap_or(TEMPO[0]);
    let flat = ((b[0] - a[0]).abs() / along).max(turn(plan, a[2], b[2]).abs() / across);
    // Across only with the load lifted.
    let top = if flat > 0.0 && plan.axis != Some([1.0, 0.0, 0.0]) {
        a[1].max(b[1]).max(0.0)
    } else {
        a[1]
    };
    let up = (top - a[1]).abs() / TEMPO[1];
    let down = (b[1] - top).abs() / TEMPO[1];
    ([up, flat, down], top)
}

/// Seconds from position `from` to `to`.
pub fn seconds(plan: &Plan, from: usize, to: usize) -> f64 {
    let ([up, flat, down], _) = legs(plan, plan.spots[from], plan.spots[to]);
    (up + flat + down).max(SWITCH_S)
}

/// `[x, height, z or degrees, share of the move done 0–1]`, `t` seconds after it began.
pub fn pose(plan: &Plan, from: usize, to: usize, t: f64) -> [f64; 4] {
    let t = if t.is_finite() { t.max(0.0) } else { 1.0e9 };
    let (a, b) = (plan.spots[from], plan.spots[to]);
    let ([up, flat, down], top) = legs(plan, a, b);
    let part = |start: f64, long: f64| {
        let s = if long > 0.0 {
            ((t - start) / long).clamp(0.0, 1.0)
        } else {
            f64::from(u8::from(t >= start))
        };
        s * s * (3.0 - 2.0 * s)
    };
    let mix = |p: f64, q: f64, s: f64| p + (q - p) * s;
    let across = part(up, flat);
    let y = if t < up {
        mix(a[1], top, part(0.0, up))
    } else {
        mix(top, b[1], part(up + flat, down))
    };
    let done = (t / seconds(plan, from, to)).min(1.0);
    let angle = a[2] + turn(plan, a[2], b[2]) * across;
    [mix(a[0], b[0], across), y, angle, done]
}

#[derive(Clone, Debug)]
pub struct Device {
    pub plan: Plan,
    pub from: usize,
    pub to: usize,
    pub t: f64,
}

impl Device {
    /// None for a plan without a usable position.
    pub fn new(plan: Plan) -> Option<Device> {
        let at = plan.start;
        (at < plan.spots.len()).then_some(Device {
            plan,
            from: at,
            to: at,
            t: 1.0e6,
        })
    }

    pub fn moving(&self) -> bool {
        self.from != self.to && self.t < seconds(&self.plan, self.from, self.to)
    }

    pub fn at_rest(&self) -> bool {
        self.to == 0 && !self.moving()
    }

    pub fn go(&mut self, to: usize) {
        if to < self.plan.spots.len() && to != self.to {
            self.from = self.to;
            self.to = to;
            self.t = 0.0;
        }
    }

    pub fn next(&mut self) {
        self.go((self.to + 1) % self.plan.spots.len());
    }

    /// Position `by` further on; a machine that is not round stops at its ends.
    pub fn further(&self, by: i64) -> usize {
        let (count, to) = (self.plan.spots.len() as i64, self.to as i64 + by);
        let to = if self.plan.round {
            to.rem_euclid(count)
        } else {
            to.clamp(0, count - 1)
        };
        to as usize
    }

    /// Returns whether it went back by itself.
    pub fn step(&mut self, dt: f64) -> bool {
        self.t = (self.t + dt.max(0.0)).min(1.0e6);
        let over = self.to != 0 && self.plan.lasts.is_some_and(|s| self.t >= s);
        if over {
            self.go(0);
        }
        over
    }
}
