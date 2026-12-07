//! Godot binding (`LifeNative`): JSON text in, JSON text out, no rules of its own.
//!
//! Changing calls return `{"leben": …, "abrechnung": … | null, "fehler": ""}`. The section is
//! read, settled and then changed, so a finished shift is never lost (`end_shift` settles itself).

use godot::prelude::*;
use serde_json::{Value, json};

use super::jobs::{self, Abrechnung};
use super::lesen::lesen;
use super::{Fehler, Leben, handy, kontakte};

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
    encode(&json!({"leben": leben, "abrechnung": settled.or(done), "fehler": error}))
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
        encode(&out)
    }

    /// The validated phone settings; "" gives the defaults.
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

    #[func]
    fn change_contact(raw: GString, id: GString, add: bool, known: bool, now: i64) -> GString {
        change(&raw, now, |leben| {
            kontakte::aendern(leben, &id.to_string(), add, known, now).map(|()| None)
        })
    }
}
