//! Soft cross-fades: the heard gains follow the targets with a rate limit, and small
//! target changes inside a dead band are ignored (hysteresis), so standing on a district
//! border never makes the mix flutter.

use super::{Gains, LAYERS};

/// Targets that differ less than this from the held target are ignored.
pub const DEAD_BAND: f32 = 0.04;
/// Largest change per second (linear amplitude) while walking or driving.
pub const RATE: f32 = 0.2;
/// Faster rate for place changes (door, car): a few tenths of a second.
pub const FAST_RATE: f32 = 1.5;

/// Heard and held gains per layer.
#[derive(Clone, Debug, Default)]
pub struct Fader {
    pub now: Gains,
    held: Gains,
    started: bool,
}

impl Fader {
    /// Takes over new targets and moves `dt` seconds towards them; `fast` for place changes.
    pub fn step(&mut self, target: &Gains, dt: f32, fast: bool) -> Gains {
        if !self.started {
            // First call: start right at the mix (fade-in comes from the loop players).
            self.started = true;
            self.held = *target;
            self.now = *target;
            return self.now;
        }
        for (l, &t) in target.iter().enumerate().take(LAYERS) {
            // Silence and full level always count, otherwise only clear changes.
            if (t - self.held[l]).abs() > DEAD_BAND || t <= 0.0 || fast {
                self.held[l] = t;
            }
            let max = if fast { FAST_RATE } else { RATE } * dt.max(0.0);
            let d = (self.held[l] - self.now[l]).clamp(-max, max);
            self.now[l] += d;
        }
        self.now
    }
}
