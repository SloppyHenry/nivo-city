//! Godot binding of the shops (`geschaeft.rs`, `geschaeft_ort.rs`): JSON text in, JSON text out.

use godot::prelude::*;
use serde_json::{Value, json};

use super::geschaeft::{self, ARTEN};
use super::geschaeft_ort::{self, Gebaeude};
use super::lesen::lesen;

/// Numbers per building in `place`: door x, z, outward x, z, door width.
const JE_GEBAEUDE: usize = 5;

fn value(raw: &GString) -> Value {
    serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null)
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct ShopNative;

#[godot_api]
impl ShopNative {
    /// All shop kinds with their goods as JSON list.
    #[func]
    fn catalog() -> GString {
        GString::from(&json!(*ARTEN).to_string())
    }

    /// Shops and vending machines for the buildings: `models` ("group/name") and per model
    /// door x, z, outward x, z and door width in `data`. JSON list of places.
    #[func]
    fn place(models: PackedStringArray, data: PackedFloat32Array) -> GString {
        let d = data.as_slice();
        let gebaeude: Vec<Gebaeude> = models
            .as_slice()
            .iter()
            .enumerate()
            .filter_map(|(i, m)| {
                let v = d.get(i * JE_GEBAEUDE..(i + 1) * JE_GEBAEUDE)?;
                Some(Gebaeude {
                    modell: m.to_string(),
                    x: f64::from(v[0]),
                    z: f64::from(v[1]),
                    ox: f64::from(v[2]),
                    oz: f64::from(v[3]),
                    breite: f64::from(v[4]),
                })
            })
            .collect();
        GString::from(&json!(geschaeft_ort::verteilen(&gebaeude)).to_string())
    }

    /// Buys `count` of `ware` in a shop of kind `kind`. Returns `{"leben", "fehler", "kosten",
    /// "avatar" (null = unchanged), "text"}`; with an error `leben` is unchanged.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn buy(
        raw: GString,
        kind: GString,
        ware: GString,
        count: i64,
        cash: i64,
        hour: f64,
        avatar: GString,
        now: i64,
    ) -> GString {
        let mut leben = lesen(&value(&raw), now);
        let vorher = leben.clone();
        let figur = value(&avatar);
        let out = match geschaeft::kaufen(
            &mut leben,
            &kind.to_string(),
            &ware.to_string(),
            count,
            cash,
            hour,
            &figur,
        ) {
            Ok(k) => json!({
                "leben": leben, "fehler": "", "kosten": k.kosten, "avatar": k.avatar, "text": k.text,
            }),
            Err(w) => json!({
                "leben": vorher, "fehler": w.text(), "kosten": 0, "avatar": null, "text": "",
            }),
        };
        GString::from(&out.to_string())
    }
}
