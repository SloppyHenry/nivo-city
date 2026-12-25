//! Godot binding of the music rules (`musik.rs`): JSON text in, JSON text out.

use godot::prelude::*;
use serde_json::{Value, json};

use super::musik::{self, KATALOG};
use super::{auto_musik, tuning::Bauplan};
use crate::show::beat;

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

    /// What others hear from the car with build `plan` as JSON (`auto_musik::fuer_andere`),
    /// `{}` for nothing.
    #[func]
    fn outside(raw: GString, now_ms: i64, plan: GString) -> GString {
        let m = musik::lesen(&value(&raw), &KATALOG);
        let plan: Bauplan = serde_json::from_value(value(&plan)).unwrap_or_default();
        let heard = auto_musik::fuer_andere(&m, &KATALOG, now_ms, auto_musik::stufe(&plan));
        encode(&heard.unwrap_or_else(|| json!({})))
    }

    /// Size 0 to 3 of the stereo in the car with build `plan`.
    #[func]
    fn stereo(plan: GString) -> i64 {
        auto_musik::stufe(&serde_json::from_value(value(&plan)).unwrap_or_default())
    }

    /// The beat at `pos_ms` of a track: x = part of the beat that is over (0 to 1), y = strength
    /// of the music there (0 to 1).
    #[func]
    fn beat(title: GString, pos_ms: i64) -> Vector2 {
        let title = title.to_string();
        let at = beat::at(&title, pos_ms);
        let strength = beat::track(&title).map_or(0.5, |t| t.mean(at.bar, 1));
        Vector2::new(at.beats.rem_euclid(1.0) as f32, strength)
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
