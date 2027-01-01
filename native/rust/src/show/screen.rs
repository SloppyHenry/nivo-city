//! The LED walls: which picture shows and how its layers move. Pictures glide and breathe,
//! they never blink; brightness changes at most once in two seconds.

use std::f64::consts::TAU;

use super::beat::{BEATS, Moment};
use super::desk::Desk;
use super::hash;
use super::scene::{PHRASE, Scene};

/// Phrases a picture stays.
const STAY: usize = 2;
/// Seconds the pattern takes for the width of the wall, the figure for a turn and for once up
/// and down, and the wall for one swell of its brightness.
const DRIFT_S: f64 = 50.0;
const TURN_S: f64 = 40.0;
const SWAY_S: f64 = 5.0;
const SWELL_S: f64 = 8.0;
const SWAY: f64 = 0.02;
const SWELL: f64 = 0.1;
/// A film has this many frames and plays 8 of them per beat; above this tempo and for the
/// gentle setting half as many.
const FRAMES: f64 = 32.0;
const FAST_BPM: f64 = 120.0;
/// The figure grows by this much on the beat.
const BEAT_GROW: f64 = 0.03;

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Screen {
    /// Picture shown now and the one before it.
    pub picture: usize,
    pub before: usize,
    /// 0..1: how far the new one has faded in.
    pub fade: f32,
    /// Way of the pattern (widths), turn (0..1) and height of the figure, its size.
    pub drift: f32,
    pub turn: f32,
    pub sway: f32,
    pub size: f32,
    pub bright: f32,
    /// Frame of the films now.
    pub frame: f32,
}

impl Screen {
    pub fn numbers(&self) -> [f32; 9] {
        [
            self.picture as f32,
            self.before as f32,
            self.fade,
            self.drift,
            self.turn,
            self.sway,
            self.size,
            self.bright,
            self.frame,
        ]
    }
}

/// Frame of a film at `m`: 32 frames are four beats.
fn frame(m: &Moment, gentle: bool) -> f32 {
    let half = gentle || 60.0 / m.beat_s > FAST_BPM;
    let per_beat = if half { 4.0 } else { 8.0 };
    (m.beats * per_beat).rem_euclid(FRAMES).floor() as f32
}

/// Each picture once per round, a different order per track and place.
fn picture(id: &str, seed: u64, part: usize, pictures: usize) -> usize {
    let n = pictures.max(1) as u64;
    ((hash(id, seed ^ 0x1ed) % n + part as u64) % n) as usize
}

/// The wall `pos_ms` into the track `id`, with `pictures` to choose from.
pub fn at(
    id: &str,
    seed: u64,
    m: &Moment,
    pos_ms: i64,
    desk: &Desk,
    gentle: bool,
    pictures: usize,
) -> Screen {
    let long = (PHRASE * STAY) as f64 * BEATS;
    let part = (m.beats / long) as usize;
    let since = m.beats - part as f64 * long;
    let s = pos_ms.max(0) as f64 / 1000.0;
    let wave = |period: f64| libm::sin(s / period * TAU);
    let beat = if gentle {
        0.0
    } else {
        // Up softly before the beat, down after it.
        libm::pow(0.5 + 0.5 * libm::cos(m.beats * TAU), 3.0)
    };
    let dark = id.is_empty() || desk.scene() == Some(Scene::Blackout);
    let k = (since / BEATS).clamp(0.0, 1.0);
    Screen {
        picture: picture(id, seed, part, pictures),
        before: picture(id, seed, part.saturating_sub(1), pictures),
        fade: (k * k * (3.0 - 2.0 * k)) as f32,
        drift: (s / DRIFT_S).fract() as f32,
        turn: (s / TURN_S).fract() as f32,
        sway: (SWAY * wave(SWAY_S)) as f32,
        size: (1.0 + BEAT_GROW * beat) as f32,
        bright: if dark {
            0.0
        } else {
            (0.9 + SWELL * wave(SWELL_S)) as f32 * desk.hell.unwrap_or(1.0)
        },
        frame: frame(m, gentle),
    }
}
