//! Movement of one barrier. It opens for one car, waits until that car is through and never
//! comes down on anyone: whatever is under the boom keeps it up.

/// Opening or closing takes this long (s).
pub const MOVE_S: f64 = 1.4;
/// Stays open this long after its car went through (s).
const AFTER_S: f64 = 0.8;
/// A car that does not come is waited for this long (s).
const WAIT_S: f64 = 30.0;
/// Below this opening the boom blocks the way.
const FREE_FROM: f64 = 0.85;
/// Without an answer of the server the way out opens by itself after this long (s).
pub const HELP_S: f64 = 10.0;

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Barrier {
    /// 0 closed to 1 open.
    pub open: f64,
    /// The car it was opened for; None = closing or closed.
    pub car: Option<String>,
    left: f64,
}

/// What a step brought.
#[derive(Clone, Debug, PartialEq)]
pub enum Step {
    Nothing,
    /// Starts to close; the car named never went through.
    GaveUp(String),
}

impl Barrier {
    pub fn open_for(&mut self, car: &str) {
        self.car = Some(car.to_string());
        self.left = WAIT_S;
    }

    /// `car` went through.
    pub fn passed(&mut self, car: &str) {
        if self.car.as_deref() == Some(car) {
            self.left = AFTER_S;
            self.car = Some(String::new());
        }
    }

    pub fn wants_open(&self) -> bool {
        self.car.is_some()
    }

    pub fn blocks(&self) -> bool {
        self.open < FREE_FROM
    }

    /// `under`: anyone or anything under the boom.
    pub fn step(&mut self, dt: f64, under: bool) -> Step {
        let dt = if dt.is_finite() { dt.max(0.0) } else { 0.0 };
        let mut out = Step::Nothing;
        if self.car.is_some() && !under {
            self.left -= dt;
            if self.left <= 0.0 {
                let car = self.car.take().unwrap_or_default();
                if !car.is_empty() {
                    out = Step::GaveUp(car);
                }
            }
        }
        // A closed boom stays down even if someone walks through beside or below it.
        let up = self.car.is_some() || (under && self.open > 0.0);
        let way = dt / MOVE_S;
        self.open = if up { self.open + way } else { self.open - way }.clamp(0.0, 1.0);
        out
    }
}
