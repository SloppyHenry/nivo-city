//! Godot binding of the shops (`geschaeft.rs`, `geschaeft_ort.rs`): JSON text in, JSON text out.

use godot::prelude::*;
use serde_json::{Value, json};

use super::geschaeft::{self, Weigerung};
use super::geschaeft_kasse::{self, Kasse};
use super::geschaeft_ort::{self, Gebaeude, Ort};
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
    /// All shop kinds with their goods at `percent` of the catalog prices, as JSON list.
    #[func]
    fn catalog(percent: i64) -> GString {
        GString::from(&json!(geschaeft_kasse::arten_zum(percent)).to_string())
    }

    /// The places of `place` (JSON list) for the phone at game hour `hour`, as JSON list.
    #[func]
    fn phone_places(places: GString, hour: f64) -> GString {
        let orte: Vec<Ort> = value(&places)
            .as_array()
            .map(|a| {
                a.iter()
                    .filter_map(|v| serde_json::from_value(v.clone()).ok())
                    .collect()
            })
            .unwrap_or_default();
        GString::from(&json!(geschaeft_kasse::fuer_handy(&orte, hour)).to_string())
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

    /// Buys `count` of `ware` in a shop of kind `kind`. `till`: `{"bar", "stunde", "prozent"}`.
    /// Returns `{"leben", "fehler", "kosten", "avatar" (null = unchanged), "text"}`; with an
    /// error `leben` is unchanged.
    #[func]
    fn buy(
        raw: GString,
        kind: GString,
        ware: GString,
        count: i64,
        till: GString,
        avatar: GString,
        now: i64,
    ) -> GString {
        let mut leben = lesen(&value(&raw), now);
        let vorher = leben.clone();
        let t = value(&till);
        let kasse = Kasse {
            bargeld: t["bar"].as_f64().unwrap_or(0.0) as i64,
            stunde: t["stunde"].as_f64().unwrap_or(0.0),
            prozent: t["prozent"]
                .as_f64()
                .map_or(geschaeft_kasse::PROZENT_NORMAL, |p| p as i64),
        };
        let figur = value(&avatar);
        let k = &kind.to_string();
        let w = &ware.to_string();
        let out = match geschaeft::kaufen_bei(&mut leben, k, w, count, &kasse, &figur) {
            Ok(k) => json!({
                "leben": leben, "fehler": "", "kosten": k.kosten, "avatar": k.avatar, "text": k.text,
            }),
            Err(w) => json!({
                "leben": vorher, "fehler": Weigerung::text(&w), "kosten": 0, "avatar": null, "text": "",
            }),
        };
        GString::from(&out.to_string())
    }
}
