//! Godot binding: JSON text in, JSON text out.

use godot::prelude::*;
use serde::Deserialize;
use serde_json::{Value, json};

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
