//! Godot binding of the relationships with residents (`beziehung.rs`): JSON text in and out
//! as the other `LifeNative` calls do. The section is `{"bew:<id>": {...}}`.

use godot::prelude::*;
use serde_json::{Value, json};

use super::beziehung;
use super::node::LifeNative;

fn value(raw: &GString) -> Value {
    serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null)
}

fn encode(value: &Value) -> GString {
    GString::from(&value.to_string())
}

#[godot_api(secondary)]
impl LifeNative {
    /// The validated section `beziehungen`.
    #[func]
    fn relations_sanitize(raw: GString) -> GString {
        encode(&beziehung::lesen(&value(&raw)))
    }

    /// Changes resident `key` by `amount`: `{"beziehungen": …, "nachricht": ""}`; the message
    /// is set if the resident became friendlier and is known.
    #[func]
    fn relations_change(raw: GString, key: GString, amount: i64, now: i64) -> GString {
        let mut section = beziehung::lesen(&value(&raw));
        let text = beziehung::aendern(&mut section, &key.to_string(), amount, now);
        encode(&json!({"beziehungen": section, "nachricht": text.unwrap_or_default()}))
    }

    /// The player got to know resident `key`: `{"beziehungen": …, "neu": bool}`.
    #[func]
    fn relations_know(raw: GString, key: GString, now: i64) -> GString {
        let mut section = beziehung::lesen(&value(&raw));
        let neu = beziehung::kennenlernen(&mut section, &key.to_string(), now);
        encode(&json!({"beziehungen": section, "neu": neu}))
    }

    /// Value and stage of `key`: `{"wert", "stufe", "wort", "kennt"}`.
    #[func]
    fn relations_state(raw: GString, key: GString) -> GString {
        let section = beziehung::lesen(&value(&raw));
        let wert = beziehung::wert(&section, &key.to_string());
        let stufe = beziehung::stufe(wert);
        let kennt = section[key.to_string()]["kennt"] == true;
        encode(
            &json!({"wert": wert, "stufe": stufe, "wort": beziehung::wort(stufe), "kennt": kennt}),
        )
    }

    /// Values of the residents the player has met: `{"bew:<id>": value}` for the crowd sim.
    #[func]
    fn relations_values(raw: GString) -> GString {
        let section = beziehung::lesen(&value(&raw));
        let out: serde_json::Map<String, Value> = section
            .as_object()
            .into_iter()
            .flatten()
            .map(|(k, e)| (k.clone(), e["wert"].clone()))
            .collect();
        encode(&Value::Object(out))
    }

    /// The known residents as contacts for the apps.
    #[func]
    fn relations_contacts(raw: GString) -> GString {
        let section = beziehung::lesen(&value(&raw));
        let list: Vec<Value> = section
            .as_object()
            .into_iter()
            .flatten()
            .filter(|(_, e)| e["kennt"] == true)
            .filter_map(|(k, e)| {
                let wert = e["wert"].as_i64().unwrap_or(0);
                let (name, rolle) = beziehung::beschriftung(k, &json!({"beziehung": wert}))?;
                Some(
                    json!({"id": k, "art": "bewohner", "seit": e["seit"], "name": name,
                    "rolle": rolle, "beziehung": wert}),
                )
            })
            .collect();
        encode(&Value::Array(list))
    }
}
