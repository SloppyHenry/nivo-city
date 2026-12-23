//! Where a track is: bar, beat and how strong the music is there.

use std::collections::HashMap;
use std::sync::LazyLock;

use serde::Deserialize;

pub const BEATS: f64 = 4.0;
/// Bar length (s) of a track without measured bars.
const UNKNOWN_BAR_S: f64 = 2.2;
/// Bars outside these lengths (s) are measuring errors at the edges of a track.
const BAR_S: (f64, f64) = (0.9, 6.0);

#[derive(Debug, Default, Deserialize)]
pub struct Track {
    /// Start of every bar (ms).
    pub takte: Vec<i64>,
    /// Strength per bar, one digit each.
    pub kraft: String,
}

static TRACKS: LazyLock<HashMap<String, Track>> = LazyLock::new(|| {
    serde_json::from_str(include_str!("../../../../resources/musik/takt.json"))
        .expect("resources/musik/takt.json is broken")
});

pub fn track(id: &str) -> Option<&'static Track> {
    TRACKS.get(id)
}

impl Track {
    pub fn bars(&self) -> usize {
        self.takte.len()
    }

    /// Strength 0..1 of bar `bar`; beyond the end that of the last one.
    fn strength(&self, bar: usize) -> f32 {
        let digits = self.kraft.as_bytes();
        let last = digits.len().saturating_sub(1);
        digits
            .get(bar.min(last))
            .map_or(0.5, |d| f32::from(d - b'0') / 9.0)
    }

    /// Mean strength of the bars `from..from + n`.
    pub fn mean(&self, from: usize, n: usize) -> f32 {
        (from..from + n).map(|b| self.strength(b)).sum::<f32>() / n.max(1) as f32
    }
}

/// A moment of a track.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Moment {
    pub bar: usize,
    /// Beats since bar 0, running on evenly.
    pub beats: f64,
    /// Length of a beat now (s).
    pub beat_s: f64,
}

impl Moment {
    /// 0..4 within the bar.
    pub fn in_bar(&self) -> f64 {
        self.beats - self.bar as f64 * BEATS
    }
}

/// The moment `pos_ms` into the track `id`; without measured bars an even slow beat.
pub fn at(id: &str, pos_ms: i64) -> Moment {
    let bars = track(id).map_or(&[][..], |t| &t.takte);
    let next = bars.partition_point(|&b| b <= pos_ms);
    let unknown = UNKNOWN_BAR_S * 1000.0;
    let usual = match bars {
        [first, .., last] => (last - first) as f64 / (bars.len() - 1) as f64,
        _ => unknown,
    };
    let (bar, start, length) = if next == 0 {
        // Before the first measured bar: its lead-in counts as standing still at bar 0.
        (0, bars.first().map_or(0.0, |&b| b as f64), usual)
    } else {
        let start = bars[next - 1] as f64;
        let length = bars.get(next).map_or(usual, |&b| b as f64 - start);
        (next - 1, start, length)
    };
    let length = length.clamp(BAR_S.0 * 1000.0, BAR_S.1 * 1000.0);
    let part = ((pos_ms as f64 - start) / length).max(0.0);
    // Inside the list a bar never runs over; past its end (or without one) it goes on evenly.
    let part = if next > 0 && next < bars.len() {
        part.min(0.9999)
    } else {
        part
    };
    let bar = bar + part as usize;
    Moment {
        bar,
        beats: (bar as f64 + part.fract()) * BEATS,
        beat_s: length / 1000.0 / BEATS,
    }
}
