//! What one lamp does at a moment: where it points, how bright and in which color.

use std::f64::consts::PI;

use super::beat::Moment;
use super::desk::Desk;
use super::rig::{Kind, Lamp};
use super::scene::{Cue, Scene};

/// Colors of the show, handed in from `NeonPalette`: cyan, violet, pink, yellow, green, white.
pub const PALETTE: usize = 6;
pub const WHITE: usize = 5;
/// Single lights on a LED bar.
pub const FIELDS: usize = 12;
/// Never more flashes per second than this, whatever the tempo or the desk.
pub const FLASH_HZ: f64 = 2.9;
/// With "reduce flashing" a dark beat keeps this much.
const DIM_ONLY: f32 = 0.45;

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct State {
    /// Turn around the mount and tilt away from it (rad).
    pub pan: f32,
    pub tilt: f32,
    /// 0..1.
    pub bright: f32,
    /// Share of the second color.
    pub mix: f32,
    /// Share of white.
    pub white: f32,
    pub fields: [f32; FIELDS],
}

/// Everything a lamp needs to know about the moment.
pub struct Now<'a> {
    pub moment: Moment,
    pub cue: Cue,
    pub desk: &'a Desk,
    /// "Reduce flashing" is on.
    pub gentle: bool,
}

fn wave(x: f64) -> f32 {
    libm::sin(x) as f32
}

/// 1 on the beat, falling off until the next one.
fn pulse(beats: f64) -> f32 {
    libm::exp(-3.2 * beats.rem_euclid(1.0)) as f32
}

impl Now<'_> {
    fn beats(&self) -> f64 {
        self.moment.beats
    }

    /// Clock of the movements (beats).
    fn ride(&self) -> f64 {
        self.moment.beats * f64::from(self.desk.tempo.unwrap_or(1.0))
    }

    /// Emphasis of the beat; even with "reduce flashing" or a beat faster than the limit.
    fn accent(&self) -> f32 {
        if self.gentle || self.moment.beat_s < 1.0 / FLASH_HZ {
            0.55
        } else {
            pulse(self.beats())
        }
    }

    /// The strobe, 0..1: whole flashes per beat below [`FLASH_HZ`], all lamps together.
    /// Gentle: a slow swell over four beats.
    pub fn flash(&self) -> f32 {
        if self.gentle {
            return 0.3 + 0.15 * wave(self.beats() * PI / 2.0);
        }
        let per_beat = (FLASH_HZ * self.moment.beat_s).floor();
        let rate = if per_beat >= 1.0 {
            per_beat.min(2.0)
        } else {
            0.5
        };
        let part = (self.beats() * rate).rem_euclid(1.0);
        if part < 0.22 {
            1.0 - part as f32 * 2.0
        } else {
            0.0
        }
    }
}

pub fn state(l: &Lamp, now: &Now) -> State {
    let cue = &now.cue;
    let mut s = in_scene(l, now, cue.scene, cue.since / cue.lasts.max(1.0));
    // Movements glide into the new scene within a beat; light only fades where it is no cut.
    if cue.since < 1.0 && cue.before != cue.scene {
        let old = in_scene(l, now, cue.before, 1.0);
        let k = cue.since as f32;
        let k = k * k * (3.0 - 2.0 * k);
        s.pan = old.pan + (s.pan - old.pan) * k;
        s.tilt = old.tilt + (s.tilt - old.tilt) * k;
        let cut = matches!(cue.scene, Scene::Strobo | Scene::Blackout | Scene::Drop);
        if !cut || now.gentle {
            s.bright = old.bright + (s.bright - old.bright) * k;
        }
    }
    let width = now.desk.bewegung.unwrap_or(1.0);
    s.pan = (s.pan * width).clamp(-l.kind.max_pan(), l.kind.max_pan());
    s.tilt = (s.tilt * width).clamp(-l.kind.max_tilt(), l.kind.max_tilt());
    s.bright = (s.bright * now.desk.hell.unwrap_or(1.0)).clamp(0.0, 1.0);
    s
}

fn in_scene(l: &Lamp, now: &Now, scene: Scene, part: f64) -> State {
    let mut s = match l.kind {
        Kind::Beam | Kind::Spot | Kind::Wash => head(l, now, scene, part),
        Kind::Laser => laser(l, now, scene, part),
        Kind::LedBar => bar(l, now, scene, part),
        Kind::Strobe => State {
            tilt: 0.7,
            white: 1.0,
            bright: if scene == Scene::Strobo {
                now.flash()
            } else {
                0.0
            },
            ..State::default()
        },
        Kind::Blinder => blinder(now, scene),
        Kind::Par => par(l, now, scene, part),
        Kind::Co2 => State {
            white: 1.0,
            bright: jet(now, scene),
            ..State::default()
        },
        Kind::Fog => State::default(),
    };
    if scene == Scene::Blackout && l.kind != Kind::Co2 {
        s.bright = if now.gentle { s.bright * DIM_ONLY } else { 0.0 };
    }
    s
}

/// CO2 shoots up on the first two beats of a strobe or drop.
fn jet(now: &Now, scene: Scene) -> f32 {
    if scene != now.cue.scene || !matches!(scene, Scene::Drop | Scene::Strobo) {
        return 0.0;
    }
    let after = now.cue.since;
    let open = if after < 2.0 { 1.0 - after / 2.0 } else { 0.0 };
    libm::sqrt(open) as f32 * 0.8
}

/// Moving heads. `f` spreads the lamps of a row from -0.5 to 0.5, `side` mirrors left and right.
fn head(l: &Lamp, now: &Now, scene: Scene, part: f64) -> State {
    let t = now.ride();
    let f = l.spread();
    let side = if l.side == 0.0 { 1.0 } else { l.side };
    let var = now.cue.variant % 3;
    let depth = match l.kind {
        Kind::Beam => 0.0,
        Kind::Spot => 1.3,
        _ => 2.6,
    };
    let mut s = State {
        mix: if (l.index + var as usize).is_multiple_of(2) {
            0.0
        } else {
            1.0
        },
        ..State::default()
    };
    match scene {
        Scene::Ruhig => {
            s.pan = side * 0.7 + 0.9 * wave(t * PI / 32.0 + depth);
            s.tilt = 0.45 + 0.2 * wave(t * PI / 16.0 + f * 3.0 + depth);
            s.bright = [0.0, 0.3, 0.5][l.kind as usize];
            s.mix = 0.5 + 0.5 * wave(t * PI / 32.0 + f * 2.0);
        }
        Scene::Flaechen | Scene::Blackout => {
            s.pan = side * (0.8 + 0.5 * wave(t * PI / 16.0 + depth));
            s.tilt = 0.55 + 0.25 * wave(t * PI / 8.0 + f * PI + depth);
            s.bright = [0.25, 0.55, 0.9][l.kind as usize];
        }
        Scene::Aufbau => {
            let up = part as f32;
            s.pan = side * (0.3 + 1.2 * up);
            s.tilt = 0.15 + 0.95 * up + 0.08 * wave(t * PI);
            s.bright = (0.25 + 0.55 * up) * (0.6 + 0.4 * now.accent());
            s.white = 0.5 * up;
        }
        Scene::Drop => {
            let sweep = if var == 0 { t * PI / 2.0 } else { t * PI / 4.0 };
            s.pan = side * (0.6 + 0.9 * wave(t * PI / 8.0 + depth))
                + if var == 2 { f as f32 * 2.0 } else { 0.0 };
            s.tilt = 0.6 + 0.4 * wave(sweep + f * 2.0 * PI + depth);
            s.bright = [0.95, 0.8, 0.7][l.kind as usize] * (0.5 + 0.5 * now.accent());
        }
        Scene::Strobo => {
            s.pan = side * 1.2;
            s.tilt = 0.8 + f as f32 * 0.4;
            s.bright = 0.2;
        }
    }
    s
}

/// `mix` of a laser is the width of its fan; it stays above the heads ([`super::frame`]).
fn laser(l: &Lamp, now: &Now, scene: Scene, part: f64) -> State {
    let t = now.ride();
    let side = if l.side == 0.0 { 1.0 } else { l.side };
    let (bright, fan) = match scene {
        Scene::Drop => (0.9, 0.65 + 0.35 * wave(t * PI / 4.0 + l.spread())),
        Scene::Aufbau => (0.7 * part as f32, 0.1 + 0.9 * part as f32),
        Scene::Flaechen if now.cue.variant.is_multiple_of(2) => (0.35, 0.8),
        Scene::Strobo => (0.5, 1.0),
        _ => (0.0, 0.5),
    };
    State {
        pan: side * 0.35 * wave(t * PI / 8.0 + l.spread() * PI),
        tilt: 0.25 * wave(t * PI / 4.0 + f64::from(l.side)),
        bright,
        mix: fan,
        ..State::default()
    }
}

fn blinder(now: &Now, scene: Scene) -> State {
    // Warm glow at the start of a drop, dying away over four beats; no flash with "gentle".
    let start = scene == Scene::Drop && scene == now.cue.scene && !now.gentle;
    let bright = if start {
        libm::exp(-now.cue.since) as f32 * 0.6
    } else {
        0.0
    };
    State {
        tilt: 0.7,
        white: 1.0,
        bright,
        fields: [1.0; FIELDS],
        ..State::default()
    }
}

fn par(l: &Lamp, now: &Now, scene: Scene, part: f64) -> State {
    let t = now.beats();
    let bright = match scene {
        Scene::Ruhig => 0.4 + 0.15 * wave(t * PI / 8.0 + l.spread() * PI),
        Scene::Aufbau => 0.3 + 0.5 * part as f32,
        Scene::Drop => 0.45 + 0.45 * now.accent(),
        Scene::Strobo => 0.2,
        _ => 0.7,
    };
    State {
        tilt: 0.25,
        bright,
        mix: 0.5 + 0.5 * wave(t * PI / 16.0 + l.spread() * 2.0),
        ..State::default()
    }
}

/// LED bars: a light runs along all bars of a row, softly, one bar per beat at most.
fn bar(l: &Lamp, now: &Now, scene: Scene, part: f64) -> State {
    let slow = if now.gentle { 0.25 } else { 1.0 };
    let t = now.ride() * slow;
    let n = (l.count * FIELDS) as f64;
    let mut s = State {
        bright: match scene {
            Scene::Ruhig => 0.45,
            Scene::Strobo => 0.25,
            _ => 0.85,
        },
        mix: (l.index % 2) as f32,
        ..State::default()
    };
    for (k, field) in s.fields.iter_mut().enumerate() {
        let at = (l.index * FIELDS + k) as f64;
        *field = match scene {
            Scene::Aufbau => {
                let fill = part * FIELDS as f64 - k as f64;
                fill.clamp(0.08, 1.0) as f32
            }
            Scene::Drop => {
                let away = (at - t * FIELDS as f64).rem_euclid(n / l.count.min(3) as f64);
                (1.0 - away as f32 / 9.0).max(0.12)
            }
            _ => 0.55 + 0.45 * wave(at * 0.35 - t * PI / 4.0),
        };
    }
    s
}
