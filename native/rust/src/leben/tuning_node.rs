//! Godot binding of the car tuning (`tuning.rs`): JSON text in, JSON text out.

use godot::prelude::*;
use serde_json::json;

use super::tuning::{self, Bauplan, Ungueltig};

fn plan(raw: &GString) -> Bauplan {
    serde_json::from_str(&raw.to_string()).unwrap_or_else(|_| Bauplan::werk())
}

fn text(fehler: Ungueltig) -> &'static str {
    match fehler {
        Ungueltig::Wert => "Dieses Teil gibt es nicht",
        Ungueltig::Farbe => "Diese Farbe gibt es nicht",
        Ungueltig::Kennzeichen => "Nur Großbuchstaben, Ziffern und Leerzeichen, höchstens 8",
        Ungueltig::Teil => "Dieses Teil passt hier nicht",
        Ungueltig::ZuTiefOhneGewinde => "So tief geht es nur mit Gewindefahrwerk",
    }
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct TuningNative;

#[godot_api]
impl TuningNative {
    /// The factory plan as JSON.
    #[func]
    fn werk() -> GString {
        GString::from(&json!(Bauplan::werk()).to_string())
    }

    /// A plan read with defaults for missing fields, as JSON.
    #[func]
    fn sanitize(raw: GString) -> GString {
        GString::from(&json!(plan(&raw)).to_string())
    }

    /// "" when the plan is valid, otherwise the reason for the player.
    #[func]
    fn check(raw: GString) -> GString {
        GString::from(tuning::pruefen(&plan(&raw)).err().map_or("", text))
    }

    /// CR for turning plan `alt` into plan `neu`.
    #[func]
    fn cost(alt: GString, neu: GString) -> i64 {
        tuning::kosten(&plan(&alt), &plan(&neu))
    }

    /// Driving factors of a plan as JSON (`Fahrwerte`).
    #[func]
    fn values(raw: GString) -> GString {
        GString::from(&json!(tuning::fahrwerte(&plan(&raw))).to_string())
    }
}
