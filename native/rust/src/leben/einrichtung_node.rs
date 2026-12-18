//! Godot binding of apartment furnishing (`einrichtung.rs`): JSON text in, JSON text out.

use godot::prelude::*;
use serde_json::{Value, json};

use super::einrichtung::{self, Wohnungen};
use super::moebel_katalog as kat;

fn value(raw: &GString) -> Value {
    serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null)
}

fn parse(raw: &GString) -> Wohnungen {
    einrichtung::lesen(&value(raw))
}

fn encode(v: &Value) -> GString {
    GString::from(&v.to_string())
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct HomeNative;

#[godot_api]
impl HomeNative {
    /// Returns the validated `wohnungen` map.
    #[func]
    fn sanitize(raw: GString) -> GString {
        encode(&json!(parse(&raw)))
    }

    /// Full furniture, surface and color catalog for the client UI.
    #[func]
    fn catalog() -> GString {
        encode(&json!({
            "moebel": kat::katalog(),
            "oberflaechen": kat::OBERFLAECHEN,
            "farben": kat::FARBEN,
        }))
    }

    /// `stand` with names, sizes, room and surfaces for the phone app (`wohnung_handy.rs`).
    #[func]
    fn for_phone(stand: GString) -> GString {
        encode(&super::wohnung_handy::fuer_handy(&value(&stand)))
    }

    /// Ensures `owner` has a furnished apartment (starter Spilunke if new).
    /// Returns `{"wohnungen": …, "stand": …}`.
    #[func]
    fn ensure(raw: GString, owner: GString, typ: GString) -> GString {
        let mut w = parse(&raw);
        let stand =
            einrichtung::sicherstellen(&mut w, &owner.to_string(), &typ.to_string()).clone();
        encode(&json!({"wohnungen": w, "stand": stand}))
    }

    /// Current apartment state of `owner` (starter Spilunke if absent, without mutating).
    #[func]
    fn view(raw: GString, owner: GString, typ: GString) -> GString {
        let mut w = parse(&raw);
        let stand =
            einrichtung::sicherstellen(&mut w, &owner.to_string(), &typ.to_string()).clone();
        encode(&json!(stand))
    }

    /// Dry run of one action or an array of actions on `stand` (editor preview).
    /// Returns `{"fehler", "kosten", "erstattung"}`; `fehler` is `""` when all would pass.
    #[func]
    fn check(stand: GString, actions: GString, cash: i64) -> GString {
        let p = super::einrichtung_probe::probieren(&value(&stand), &value(&actions), cash);
        encode(&json!({"fehler": p.fehler, "kosten": p.kosten, "erstattung": p.erstattung}))
    }

    /// Applies an editor action (`setzen`, `bewegen`, `entfernen`, `oberflaeche`).
    /// Returns `{"wohnungen", "stand", "kosten", "erstattung", "fehler"}`.
    #[func]
    fn apply(raw: GString, owner: GString, typ: GString, action: GString, cash: i64) -> GString {
        let mut w = parse(&raw);
        match einrichtung::anwenden(
            &mut w,
            &owner.to_string(),
            &typ.to_string(),
            &value(&action),
            cash,
        ) {
            Ok(res) => encode(&json!({
                "wohnungen": w,
                "stand": res.stand,
                "kosten": res.kosten,
                "erstattung": res.erstattung,
                "fehler": "",
            })),
            Err(err) => encode(&json!({
                "wohnungen": w,
                "stand": null,
                "kosten": 0,
                "erstattung": 0,
                "fehler": err,
            })),
        }
    }
}
