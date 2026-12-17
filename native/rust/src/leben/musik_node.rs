//! Godot binding of the music rules (`musik.rs`): JSON text in, JSON text out.

use godot::prelude::*;
use serde_json::{Value, json};

use super::musik::{self, KATALOG};

fn value(raw: &GString) -> Value {
    let mut v = serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null);
    musik::ganzzahlen(&mut v);
    v
}

fn encode(v: &Value) -> GString {
    GString::from(&v.to_string())
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct MusikNative;

#[godot_api]
impl MusikNative {
    /// A stored section read with defaults, as JSON.
    #[func]
    fn sanitize(raw: GString) -> GString {
        encode(&json!(musik::lesen(&value(&raw), &KATALOG)))
    }

    /// `{"musik", "geaendert"}`: the section with the elapsed time settled; `geaendert` is true
    /// when another track started.
    #[func]
    fn settle(raw: GString, now_ms: i64) -> GString {
        let mut m = musik::lesen(&value(&raw), &KATALOG);
        let changed = musik::fortschreiben(&mut m, &KATALOG, now_ms);
        encode(&json!({"musik": m, "geaendert": changed}))
    }

    /// `{"musik", "fehler"}`; an invalid change leaves the section as it was.
    #[func]
    fn change(raw: GString, change: GString, now_ms: i64) -> GString {
        let mut m = musik::lesen(&value(&raw), &KATALOG);
        let error = musik::aendern(&mut m, &KATALOG, &value(&change), now_ms)
            .err()
            .unwrap_or("");
        encode(&json!({"musik": m, "fehler": error}))
    }

    /// The section as PC and phone show and play it (`musik::ansicht`); `place` is
    /// `fahrzeug`, `wohnung`, a building key or "" (see `musik::hoerbar`).
    #[func]
    fn view(raw: GString, now_ms: i64, place: GString) -> GString {
        let m = musik::lesen(&value(&raw), &KATALOG);
        encode(&musik::ansicht(&m, &KATALOG, now_ms, &place.to_string()))
    }

    /// Id of the station `step` places after `station` (dial of the car radio).
    #[func]
    fn station_step(station: GString, step: i64) -> GString {
        let s = musik::nachbar_sender(&KATALOG, &station.to_string(), step);
        GString::from(s.map_or("", |s| s.id.as_str()))
    }

    /// The whole catalog (stations, tracks, base URL).
    #[func]
    fn catalog() -> GString {
        encode(&musik::katalog_json(&KATALOG))
    }
}
