//! Players racing through the city: each stretch of driving far too fast counts as one
//! offence; several within a few minutes bring the police ([`super::services`]).

/// From this speed (m/s, about 72 km/h) driving counts as racing, for this long (s).
const RACING: f32 = 20.0;
const HOLD: f32 = 1.2;
/// Reports faster than this (m/s) are jumps, not driving.
const JUMP: f32 = 90.0;
/// The next offence only after this long (s); offences are forgotten after this long (s).
const PAUSE: f32 = 12.0;
const FORGET: f32 = 180.0;
/// So many offences bring the police.
pub const LIMIT: usize = 3;

#[derive(Clone, Debug, Default)]
pub struct Record {
    fast: f32,
    rest: f32,
    /// Seconds since each offence.
    ages: Vec<f32>,
}

impl Record {
    /// One step at `speed` m/s; true when an offence brings the count to [`LIMIT`].
    pub fn step(&mut self, speed: f32, dt: f32) -> bool {
        self.ages.iter_mut().for_each(|a| *a += dt);
        self.ages.retain(|&a| a < FORGET);
        self.rest = (self.rest - dt).max(0.0);
        self.fast = if (RACING..JUMP).contains(&speed) {
            self.fast + dt
        } else {
            0.0
        };
        if self.fast < HOLD || self.rest > 0.0 {
            return false;
        }
        self.rest = PAUSE;
        self.ages.push(0.0);
        self.ages.len() >= LIMIT
    }

    pub fn count(&self) -> usize {
        self.ages.len()
    }

    /// Paid or got away: a clean start.
    pub fn clear(&mut self) {
        self.ages.clear();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn three_stretches_of_racing_bring_the_police_once_is_not_enough() {
        let mut r = Record::default();
        let run = |r: &mut Record, v: f32, s: f32| {
            (0..(s / 0.1) as usize).filter(|_| r.step(v, 0.1)).count()
        };
        assert_eq!(run(&mut r, 25.0, 5.0), 0);
        assert_eq!(r.count(), 1);
        run(&mut r, 10.0, 15.0);
        assert_eq!(run(&mut r, 25.0, 5.0), 0);
        run(&mut r, 10.0, 15.0);
        assert_eq!(run(&mut r, 25.0, 5.0), 1);
        run(&mut r, 5.0, 200.0);
        assert_eq!(r.count(), 0, "old offences are forgotten");
        assert_eq!(run(&mut r, 400.0, 5.0), 0, "a jump is no driving");
        assert_eq!(r.count(), 0);
    }
}
