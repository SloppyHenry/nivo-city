//! Godot binding: JSON text in, JSON text out.

use godot::prelude::*;
use serde::Deserialize;
use serde_json::{Value, json};

use super::standort::{Klasse, Strassen, Wand, fassung, hat_wohnfassung, stamm};
use super::{MAX_TEXT, MAX_TEXT_SEITLICH, Wunsch, art, geschaefte, haus, pruefen};

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct HouseKindNative;

#[godot_api]
impl HouseKindNative {
    /// "laden", "wohnhaus" or "sonderbau"; "" for models that are no houses.
    #[func]
    fn kind(model: GString) -> GString {
        let art = art(&model.to_string()).map(|a| json!(a));
        let name = art.as_ref().and_then(Value::as_str).unwrap_or_default();
        GString::from(name)
    }

    /// The house `model` with the changes of its map entry (JSON, "" = none); "" for models
    /// that are no houses.
    #[func]
    fn house(model: GString, changes: GString) -> GString {
        let wunsch = serde_json::from_str(&changes.to_string()).unwrap_or(Value::Null);
        let wunsch = Wunsch::deserialize(&wunsch).unwrap_or_default();
        let text = haus(&model.to_string(), &wunsch).map(|h| json!(h).to_string());
        GString::from(&text.unwrap_or_default())
    }

    /// What is wrong with the changes of a map entry (JSON); empty = fine.
    #[func]
    fn check(model: GString, changes: GString) -> PackedStringArray {
        let errors = match serde_json::from_str(&changes.to_string()) {
            Ok(v) => pruefen(&model.to_string(), &v),
            Err(e) => vec![e.to_string()],
        };
        errors.iter().map(GString::from).collect()
    }

    /// The model a map names: the shop of a home version, any other model itself.
    #[func]
    fn stem(model: GString) -> GString {
        GString::from(stamm(&model.to_string()))
    }

    /// Whether the shop `model` also exists as a home.
    #[func]
    fn has_home(model: GString) -> bool {
        hat_wohnfassung(&model.to_string())
    }

    /// Longest text above the door (x) and on the upright sign (y) in characters.
    #[func]
    fn limits() -> Vector2i {
        Vector2i::new(MAX_TEXT as i32, MAX_TEXT_SEITLICH as i32)
    }

    /// All kinds of business as JSON object.
    #[func]
    fn businesses() -> GString {
        GString::from(&json!(geschaefte()).to_string())
    }
}

/// Which houses of a map are shops and which are homes ([`Strassen`]): add the streets, then ask
/// for every house.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct HousePlaceNative {
    strassen: Strassen,
}

#[godot_api]
impl HousePlaceNative {
    /// Street of `class` (`StreetGraph.Class`) along `line` (xz).
    #[func]
    fn add_street(&mut self, class: i32, line: PackedVector2Array) {
        if let Some(k) = Klasse::aus(class) {
            let linie: Vec<[f32; 2]> = line.as_slice().iter().map(|p| [p.x, p.y]).collect();
            self.strassen.dazu(k, &linie);
        }
    }

    /// Model that stands for the map entry `model` at `place`; `ground` = its rectangle (local
    /// xz, door towards -z), `changes` = JSON of the entry, "" = none.
    #[func]
    fn model_at(
        &self,
        model: GString,
        place: Transform3D,
        ground: Rect2,
        changes: GString,
    ) -> GString {
        let wunsch: Wunsch = serde_json::from_str(&changes.to_string()).unwrap_or_default();
        let wand = |x: f32, z: f32, hinaus: Vector3| {
            let (m, h) = (place * Vector3::new(x, 0.0, z), place.basis * hinaus);
            Wand {
                mitte: [m.x, m.z],
                hinaus: [h.x, h.z],
            }
        };
        let (von, bis) = (ground.position, ground.end());
        let mitte = ground.center();
        let laden = || {
            let links = wand(von.x, mitte.y, Vector3::LEFT);
            let rechts = wand(bis.x, mitte.y, Vector3::RIGHT);
            let vorn = wand(mitte.x, von.y, Vector3::FORWARD);
            self.strassen.laden(vorn, [links, rechts])
        };
        GString::from(&fassung(&model.to_string(), &wunsch, laden))
    }
}
