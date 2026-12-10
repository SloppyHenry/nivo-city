//! Godot binding (`LifeNative`): JSON text in, JSON text out, no rules of its own.
//!
//! Changing calls return `{"leben": …, "abrechnung": … | null, "fehler": ""}`. The section is
//! read, settled and then changed, so a finished shift is never lost (`end_shift` settles itself).

use godot::prelude::*;
use serde_json::{Value, json};

use super::geraet;
use super::jobs::{self, Abrechnung};
use super::lesen::lesen;
use super::praesenz::Praesenz;
use super::{Fehler, Leben, handy, inventar, kontakte, minispiel, npc_auftrag, wohnen};

fn value(raw: &GString) -> Value {
    serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null)
}

fn parse(raw: &GString, now: i64) -> Leben {
    lesen(&value(raw), now)
}

fn encode(value: &Value) -> GString {
    GString::from(&value.to_string())
}

fn change(
    raw: &GString,
    now: i64,
    op: impl FnOnce(&mut Leben) -> Result<Option<Abrechnung>, Fehler>,
) -> GString {
    let mut leben = parse(raw, now);
    let settled = jobs::abrechnen(&mut leben, now);
    let (done, error) = match op(&mut leben) {
        Ok(done) => (done, ""),
        Err(error) => (None, error.text()),
    };
    // A shift that ends at the same moment is paid together with the request's pay.
    let paid = match (settled, done) {
        (Some(shift), Some(mut own)) => {
            own.lohn += shift.lohn;
            Some(own)
        }
        (shift, own) => own.or(shift),
    };
    encode(&json!({"leben": leben, "abrechnung": paid, "fehler": error}))
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct LifeNative;

#[godot_api]
impl LifeNative {
    /// The validated section; "" gives the life of a new player.
    #[func]
    fn sanitize(raw: GString, now: i64) -> GString {
        encode(&json!(parse(&raw, now)))
    }

    /// The section with `name` (and `rolle` for NPCs) added to the contacts.
    /// `names` maps player ids to display names.
    #[func]
    fn view(raw: GString, names: GString, now: i64) -> GString {
        let names = value(&names);
        let mut out = json!(parse(&raw, now));
        kontakte::beschriften(&mut out, &names);
        inventar::beschriften(&mut out, "inventar");
        let mut offer = json!(npc_auftrag::angebot(&parse(&raw, now)));
        for def in offer.as_array_mut().into_iter().flatten() {
            for key in ["mitgeben", "braucht", "belohnung"] {
                inventar::beschriften(def, key);
            }
        }
        out["npc_angebot"] = offer;
        if let Some(result) = out.pointer_mut("/minispiel/ergebnis") {
            inventar::beschriften(result, "gegenstaende");
        }
        encode(&out)
    }

    /// The validated phone settings; "" gives the defaults.
    /// Gives the player a primary apartment if they have none (`wohnen.rs`).
    /// `houses`: `[{"id", "x", "z", "plaetze"}]`, `taken`: house ids of all other
    /// players' apartments. Returns `{"leben": …, "neu": bool}`.
    #[func]
    fn assign_home(
        raw: GString,
        houses: GString,
        taken: GString,
        near_x: f64,
        near_z: f64,
        now: i64,
    ) -> GString {
        let mut leben = parse(&raw, now);
        let haeuser = wohnen::haeuser(&value(&houses));
        let belegt: Vec<String> = value(&taken)
            .as_array()
            .map(|a| {
                a.iter()
                    .filter_map(|v| v.as_str().map(str::to_string))
                    .collect()
            })
            .unwrap_or_default();
        let neu = wohnen::zuteilen(&mut leben, &haeuser, &belegt, (near_x, near_z), now);
        encode(&json!({"leben": leben, "neu": neu}))
    }

    #[func]
    fn sanitize_phone(raw: GString) -> GString {
        encode(&json!(handy::lesen(&value(&raw))))
    }

    /// `{"handy": …, "fehler": ""}`; an invalid change leaves everything as it was.
    #[func]
    fn change_phone(raw: GString, change: GString) -> GString {
        let mut phone = handy::lesen(&value(&raw));
        let error = handy::aendern(&mut phone, &value(&change))
            .err()
            .unwrap_or("");
        encode(&json!({"handy": phone, "fehler": error}))
    }

    #[func]
    fn settle(raw: GString, now: i64) -> GString {
        change(&raw, now, |_| Ok(None))
    }

    #[func]
    fn start_shift(raw: GString, job: GString, now: i64) -> GString {
        change(&raw, now, |leben| {
            jobs::schicht_starten(leben, &job.to_string(), now).map(|()| None)
        })
    }

    #[func]
    fn end_shift(raw: GString, now: i64) -> GString {
        // Not through `change`: a shift that has just finished counts as ended, not as an error.
        let mut leben = parse(&raw, now);
        let (done, error) = match jobs::schicht_beenden(&mut leben, now) {
            Ok(done) => (Some(done), ""),
            Err(error) => (None, error.text()),
        };
        encode(&json!({"leben": leben, "abrechnung": done, "fehler": error}))
    }

    /// Makes the owned phone `device` the one in use.
    #[func]
    fn choose_device(raw: GString, device: GString, now: i64) -> GString {
        change(&raw, now, |leben| {
            geraet::waehlen(leben, &device.to_string()).map(|()| None)
        })
    }

    /// Puts an owned case on a phone; "" takes it off.
    #[func]
    fn set_case(raw: GString, device: GString, case: GString, now: i64) -> GString {
        change(&raw, now, |leben| {
            geraet::huelle_setzen(leben, &device.to_string(), &case.to_string()).map(|()| None)
        })
    }

    /// Raises (or lowers) the standing, e.g. for a confirmed order of the market.
    #[func]
    fn gain_standing(raw: GString, amount: i64, now: i64) -> GString {
        change(&raw, now, |leben| {
            leben.ruf.aendern(amount, 0);
            Ok(None)
        })
    }

    /// `action`: "annehmen" takes order `id`, "abgeben" hands the taken one in, anything else
    /// gives it up.
    #[func]
    fn npc_order(raw: GString, action: GString, id: GString, now: i64) -> GString {
        change(&raw, now, |leben| match action.to_string().as_str() {
            "annehmen" => npc_auftrag::annehmen(leben, &id.to_string(), now).map(|()| None),
            "abgeben" => npc_auftrag::abgeben(leben).map(Some),
            _ => npc_auftrag::abbrechen(leben).map(|()| None),
        })
    }

    /// `action` "starten" begins a round of `game`, anything else ends the running one with
    /// the served orders `answers` (JSON list of lists).
    #[func]
    fn minigame(
        raw: GString,
        action: GString,
        game: GString,
        answers: GString,
        now: i64,
    ) -> GString {
        change(&raw, now, |leben| {
            if action == "starten" {
                minispiel::starten(leben, &game.to_string(), now).map(|()| None)
            } else {
                minispiel::beenden(leben, &value(&answers), now).map(Some)
            }
        })
    }

    #[func]
    fn change_contact(raw: GString, id: GString, add: bool, known: bool, now: i64) -> GString {
        change(&raw, now, |leben| {
            kontakte::aendern(leben, &id.to_string(), add, known, now).map(|()| None)
        })
    }
}

/// Godot binding of [`Praesenz`]: who has the phone app open.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct PhonePresenceNative {
    inner: Praesenz,
}

#[godot_api]
impl PhonePresenceNative {
    /// True if the account's state changed.
    #[func]
    fn report(&mut self, account: GString, connection: i64, open: bool, now_ms: i64) -> bool {
        self.inner
            .melden(&account.to_string(), connection, open, now_ms)
    }

    /// Accounts whose apps have gone quiet since the last call.
    #[func]
    fn expire(&mut self, now_ms: i64) -> PackedStringArray {
        let gone = self.inner.verfallen(now_ms);
        gone.iter().map(GString::from).collect()
    }

    #[func]
    fn close_all(&mut self, account: GString) -> bool {
        self.inner.alle_zu(&account.to_string())
    }

    #[func]
    fn is_open(&self, account: GString) -> bool {
        self.inner.ist_offen(&account.to_string())
    }
}
