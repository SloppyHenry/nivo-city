//! Which scene runs: chosen per phrase of eight bars from the strength of the music. A rise
//! gets a build-up, one dark beat, a short strobe and the drop.

use serde::{Deserialize, Serialize};

use super::beat::{self, BEATS, Moment, Track};
use super::desk::Desk;
use super::hash;

pub const PHRASE: usize = 8;
/// Phrases weaker than this stay calm.
const CALM: f32 = 0.3;
/// From here on a phrase may be a drop.
const STRONG: f32 = 0.55;
/// The next phrase must be this much stronger for a build-up.
const RISE: f32 = 0.16;
/// The strobe runs at most this long (s), and never longer than two bars.
pub const STROBE_S: f64 = 4.0;

#[derive(Clone, Copy, Debug, Deserialize, Serialize, PartialEq, Eq, Hash)]
#[serde(rename_all = "lowercase")]
pub enum Scene {
    Ruhig,
    Flaechen,
    Aufbau,
    Drop,
    Strobo,
    Blackout,
}

/// The two colors of a phrase (palette of the show, see `lamp::PALETTE`). Pink never comes with
/// a second warm color, so no room turns red.
const COLORS: [[usize; 2]; 7] = [[0, 1], [3, 0], [2, 0], [1, 4], [0, 4], [1, 3], [2, 1]];

/// What runs at a moment.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Cue {
    pub scene: Scene,
    /// The scene before, faded out during the first beat.
    pub before: Scene,
    /// Beats since the scene began, and how many it lasts.
    pub since: f64,
    pub lasts: f64,
    pub colors: [usize; 2],
    /// Draws one of the variants of a movement.
    pub variant: u64,
}

fn builds_up(t: Option<&Track>, phrase: usize) -> bool {
    let Some(t) = t else { return phrase % 4 == 3 };
    if (phrase + 1) * PHRASE >= t.bars() {
        return false;
    }
    let now = t.mean(phrase * PHRASE, PHRASE);
    let next = t.mean((phrase + 1) * PHRASE, PHRASE);
    next >= STRONG && next - now >= RISE || phrase % 4 == 3 && next >= CALM
}

/// Scenes of a phrase in order with their length in beats.
fn plan(t: Option<&Track>, phrase: usize, draw: u64, beat_s: f64) -> Vec<(Scene, f64)> {
    let whole = PHRASE as f64 * BEATS;
    let power = t.map_or(0.5, |t| t.mean(phrase * PHRASE, PHRASE));
    let base = if power < CALM {
        Scene::Ruhig
    } else if power >= STRONG && !draw.is_multiple_of(3) {
        Scene::Drop
    } else {
        Scene::Flaechen
    };
    let mut out = Vec::new();
    let mut rest = whole;
    if phrase > 0 && builds_up(t, phrase - 1) {
        let bars = (STROBE_S / (beat_s * BEATS)).floor().clamp(0.0, 2.0);
        if bars > 0.0 {
            out.push((Scene::Strobo, bars * BEATS));
        }
        out.push((Scene::Drop, whole * 0.5 - bars * BEATS));
        rest = whole * 0.5;
    }
    if builds_up(t, phrase) {
        if rest > whole * 0.5 {
            out.push((base, rest - whole * 0.5));
        }
        out.push((Scene::Aufbau, whole * 0.5 - 1.0));
        out.push((Scene::Blackout, 1.0));
    } else {
        out.push((base, rest));
    }
    out
}

/// The scene of the track `id` at `m` in the place `seed`.
pub fn cue(id: &str, seed: u64, m: &Moment, desk: &Desk) -> Cue {
    let t = beat::track(id);
    let phrase = m.bar / PHRASE;
    let draw = |p: usize| hash(id, seed ^ p as u64);
    let at = m.beats - (phrase * PHRASE) as f64 * BEATS;
    let mut before = match phrase {
        0 => Scene::Blackout,
        p => plan(t, p - 1, draw(p - 1), m.beat_s).last().unwrap().0,
    };
    let (mut scene, mut since, mut lasts) = (before, at, 1.0);
    let mut start = 0.0;
    for (s, long) in plan(t, phrase, draw(phrase), m.beat_s) {
        if at < start + long || start + long >= PHRASE as f64 * BEATS {
            (scene, since, lasts) = (s, at - start, long);
            break;
        }
        before = s;
        start += long;
    }
    if let Some(s) = desk.scene() {
        (scene, before, since, lasts) = (s, s, at, PHRASE as f64 * BEATS);
    }
    Cue {
        scene,
        before,
        since,
        lasts,
        colors: colors(id, seed, phrase, desk),
        variant: draw(phrase) >> 8,
    }
}

/// Never the colors of the phrase before.
fn colors(id: &str, seed: u64, phrase: usize, desk: &Desk) -> [usize; 2] {
    if let Some(c) = desk.farbe {
        return [c.min(super::lamp::PALETTE - 1); 2];
    }
    let n = COLORS.len() as u64;
    let start = hash(id, seed) % n;
    // Steps of 1 to n - 1 through the list, a different one per place.
    let step = 1 + (hash(id, seed ^ 0x51) % (n - 1));
    COLORS[((start + step * phrase as u64) % n) as usize]
}
