//! A desk at a stage and who may do what there. The server keeps one [`Console`] per occupied
//! desk and applies every wish here; players only get the result. Each press is also kept with
//! its place in the beat and a mark, for games at the desk later on.

use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

use super::beat::{self, BEATS};
use super::desk::{Anchor, Desk};
use super::sound::Sound;

/// Scene, color, blackout and strobe change at most this often (ms): below three a second.
pub const SWITCH_MS: i64 = 400;
/// A strobe lasts this long (ms), and the next one needs this pause after it.
pub const STROBE_MS: i64 = 4000;
pub const STROBE_REST_MS: i64 = 4000;
/// Presses kept per desk.
const EVENTS: usize = 32;
/// Farther than this from the beat (ms) a press gets no mark.
const MARK_MS: f64 = 180.0;

/// What a place of use controls.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Reach {
    pub light: bool,
    pub sound: bool,
}

/// The desks among the places of a house; a DJ has both in one.
pub fn reach(art: &str) -> Reach {
    Reach {
        light: matches!(art, "dj" | "lichtpult"),
        sound: matches!(art, "dj" | "tonpult"),
    }
}

/// One press, for a later game: when, on which beat, how far off (ms, + = late), 0..1.
#[derive(Clone, Debug, Default, Deserialize, Serialize, PartialEq)]
pub struct Press {
    pub was: String,
    pub zeit_ms: i64,
    pub titel: String,
    pub takt: f64,
    pub daneben_ms: f64,
    pub wertung: f32,
}

#[derive(Clone, Debug, Default, Deserialize, Serialize, PartialEq)]
#[serde(default)]
pub struct Console {
    pub licht: Desk,
    pub ton: Sound,
    /// Server time (ms) at which the running strobe ends; 0 = none yet.
    pub strobo_bis: i64,
    pub gewechselt: i64,
    pub ereignisse: Vec<Press>,
}

/// When and to which music somebody presses.
pub struct Moment<'a> {
    pub now_ms: i64,
    pub titel: &'a str,
    pub pos_ms: i64,
}

fn press(was: &str, m: &Moment) -> Press {
    let at = beat::at(m.titel, m.pos_ms);
    let nearest = at.beats.round();
    let off = (at.beats - nearest) * at.beat_s * 1000.0;
    Press {
        was: was.to_owned(),
        zeit_ms: m.now_ms,
        titel: m.titel.to_owned(),
        takt: nearest / BEATS,
        daneben_ms: off,
        wertung: (1.0 - off.abs() / MARK_MS).max(0.0) as f32,
    }
}

/// `old` with the entries of `wish` it knows; null = back to automatic. None if broken.
fn merged<T: Serialize + for<'a> Deserialize<'a>>(old: &T, wish: &Map<String, Value>) -> Option<T> {
    let mut all = serde_json::to_value(old).ok()?;
    let fields = all.as_object_mut()?;
    for (k, v) in wish {
        if !fields.contains_key(k) {
            return None;
        }
        fields.insert(k.clone(), v.clone());
    }
    serde_json::from_value(all).ok()
}

impl Console {
    /// Applies `wish` `{licht: {…}, ton: {…}, auto: true}`; the reason if that is not possible.
    pub fn change(&mut self, wish: &Value, can: Reach, m: &Moment) -> Result<(), &'static str> {
        const BROKEN: &str = "Das kann das Pult nicht";
        if wish["auto"] == Value::Bool(true) {
            if can.light {
                let blocked = self.licht != Desk::default() && self.too_soon(m);
                if blocked {
                    return Err("Einen Moment");
                }
                self.gewechselt = m.now_ms;
                self.licht = Desk::default();
            }
            if can.sound {
                self.ton = Sound::default();
            }
            return Ok(());
        }
        let mut next = self.clone();
        if let Some(w) = wish["ton"].as_object() {
            if !can.sound {
                return Err(BROKEN);
            }
            next.ton = merged(&self.ton, w).ok_or(BROKEN)?.limited();
        }
        if let Some(w) = wish["licht"].as_object() {
            if !can.light || w.contains_key("anker") {
                return Err(BROKEN);
            }
            next.light(w, m).ok_or(BROKEN)??;
        }
        *self = next;
        Ok(())
    }

    fn too_soon(&self, m: &Moment) -> bool {
        (0..SWITCH_MS).contains(&(m.now_ms - self.gewechselt))
    }

    fn light(&mut self, w: &Map<String, Value>, m: &Moment) -> Option<Result<(), &'static str>> {
        let old = self.licht.clone();
        let mut new = merged(&old, w)?.limited();
        if new.tempo != old.tempo {
            let beats = beat::at(m.titel, m.pos_ms).beats;
            new.anker = Some(Anchor {
                titel: m.titel.to_owned(),
                takt: beats,
                fahrt: old.ride(m.titel, beats),
            });
        }
        // The strobe is a button with a clock, not a switch that stays.
        let strobe = new.strobo;
        new.strobo = false;
        let was = if strobe {
            Some("strobo")
        } else if new.blackout != old.blackout {
            Some("blackout")
        } else if new.szene != old.szene {
            Some("szene")
        } else if new.farbe != old.farbe {
            Some("farbe")
        } else {
            None
        };
        if let Some(was) = was {
            let since = m.now_ms - (self.strobo_bis - STROBE_MS);
            let again = STROBE_MS + STROBE_REST_MS;
            if strobe && self.strobo_bis > 0 && (0..again).contains(&since) {
                return Some(Err("Das Strobo braucht eine Pause"));
            }
            if self.too_soon(m) {
                return Some(Err("Einen Moment"));
            }
            self.gewechselt = m.now_ms;
            if strobe {
                self.strobo_bis = m.now_ms + STROBE_MS;
            }
            self.ereignisse.push(press(was, m));
            let extra = self.ereignisse.len().saturating_sub(EVENTS);
            self.ereignisse.drain(..extra);
        }
        self.licht = new;
        Some(Ok(()))
    }

    /// What the lamps follow at `now_ms`.
    pub fn light_at(&self, now_ms: i64) -> Desk {
        let mut d = self.licht.clone();
        // Not longer than it lasts, even if the clock was set back.
        d.strobo = (1..=STROBE_MS).contains(&(self.strobo_bis - now_ms));
        d
    }
}
