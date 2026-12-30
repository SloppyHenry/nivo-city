//! Godot binding of the car tuning (`tuning.rs`): JSON text in, JSON text out.

use godot::prelude::*;
use serde_json::json;

use super::tuning::{self, Bauplan, Ungueltig};
use super::tuning_garage::{self, Garage};
use super::{tuning_teile, tuning_vinyl};

fn plan(raw: &GString) -> Bauplan {
    tuning_vinyl::umgezogen(
        serde_json::from_str(&raw.to_string()).unwrap_or_else(|_| Bauplan::werk()),
    )
}

fn garage(raw: &GString) -> Garage {
    let g: Garage = serde_json::from_str(&raw.to_string()).unwrap_or_default();
    g.into_iter()
        .map(|(typ, p)| (typ, tuning_vinyl::umgezogen(p)))
        .collect()
}

fn text(fehler: Ungueltig) -> &'static str {
    match fehler {
        Ungueltig::Wert => "Dieses Teil gibt es nicht",
        Ungueltig::Farbe => "Diese Farbe gibt es nicht",
        Ungueltig::Kennzeichen => "Nur Großbuchstaben, Ziffern und Leerzeichen, höchstens 8",
        Ungueltig::Teil => "Dieses Teil passt hier nicht",
        Ungueltig::ZuTiefOhneGewinde => "So tief geht es nur mit Gewindefahrwerk",
        Ungueltig::Felgengroesse => "So große Felgen passen nicht in die Radkästen",
        Ungueltig::Vinyl => "Dieses Vinyl gibt es nicht",
        Ungueltig::Modell => "Dieses Auto gibt es hier nicht",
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

    /// Cars for sale as JSON `[[type, price], …]`; the first belongs to everybody.
    #[func]
    fn cars() -> GString {
        GString::from(&json!(tuning_garage::AUTOS).to_string())
    }

    /// Turns the active plan `alt` into `neu`, which may be another car: `{kosten, garage}`.
    #[func]
    fn swap(alt: GString, stored: GString, neu: GString) -> GString {
        let w = tuning_garage::wechseln(&plan(&alt), &garage(&stored), &plan(&neu));
        GString::from(&json!(w).to_string())
    }

    /// The stored garage without unknown cars and without the active car `alt`, as JSON.
    #[func]
    fn sanitize_garage(alt: GString, stored: GString) -> GString {
        let g = tuning_garage::bereinigt(garage(&stored), &plan(&alt));
        GString::from(&json!(g).to_string())
    }

    /// Parts with their own name and price as JSON `[{id, name_de, name_en, preis}, …]`.
    #[func]
    fn parts() -> GString {
        GString::from(&json!(tuning_teile::teile()).to_string())
    }

    /// Biggest rim size (index of the plan's `zoll`) for car type `typ`.
    #[func]
    fn biggest_rim(typ: GString) -> i64 {
        let most = tuning_garage::zoll_max(&typ.to_string());
        let fits = tuning::FELGE_ZOLL.iter().filter(|z| **z <= most);
        fits.count() as i64 - 1
    }

    /// Vinyl motifs with names, groups, prices, colours and their place in the atlas, as JSON.
    #[func]
    fn vinyls() -> GString {
        GString::from(&tuning_vinyl::katalog().to_string())
    }

    /// Driving factors of a plan as JSON (`Fahrwerte`).
    #[func]
    fn values(raw: GString) -> GString {
        GString::from(&json!(tuning::fahrwerte(&plan(&raw))).to_string())
    }
}
