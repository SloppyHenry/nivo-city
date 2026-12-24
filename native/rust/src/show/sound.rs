//! The sound desk of a hall: what somebody sets there, limited so that it can neither hurt
//! ears nor howl.

use serde::{Deserialize, Serialize};

/// Most and least of a tone control (dB).
pub const TONE_DB: (f32, f32) = (-12.0, 6.0);

#[derive(Clone, Copy, Debug, Deserialize, Serialize, PartialEq)]
#[serde(default)]
pub struct Sound {
    /// Loudness, 1 = as without a desk.
    pub laut: f32,
    /// Tone controls (dB).
    pub bass: f32,
    pub mitten: f32,
    pub hoehen: f32,
    /// Effects, 0 = off .. 1.
    pub hall: f32,
    pub echo: f32,
    pub filter: f32,
}

impl Default for Sound {
    fn default() -> Self {
        Sound {
            laut: 1.0,
            bass: 0.0,
            mitten: 0.0,
            hoehen: 0.0,
            hall: 0.0,
            echo: 0.0,
            filter: 0.0,
        }
    }
}

impl Sound {
    pub fn limited(self) -> Sound {
        let usual = Sound::default();
        let fit = |v: f32, lo: f32, hi: f32, usual: f32| {
            if v.is_finite() {
                v.clamp(lo, hi)
            } else {
                usual
            }
        };
        let tone = |v| fit(v, TONE_DB.0, TONE_DB.1, 0.0);
        let part = |v| fit(v, 0.0, 1.0, 0.0);
        Sound {
            laut: fit(self.laut, 0.0, 1.0, usual.laut),
            bass: tone(self.bass),
            mitten: tone(self.mitten),
            hoehen: tone(self.hoehen),
            hall: part(self.hall),
            echo: part(self.echo),
            filter: part(self.filter),
        }
    }
}
