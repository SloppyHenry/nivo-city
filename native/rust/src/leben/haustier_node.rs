//! Godot binding of the pets (`haustier.rs`, `haustier_aktion.rs`): JSON text in, JSON out.

use godot::prelude::*;
use serde_json::{Value, json};

use super::haustier::{self, ARTEN, Tiere};
use super::haustier_aktion as aktion;
use super::haustier_handy as handy;
use super::lesen::lesen;

fn value(raw: &GString) -> Value {
    serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null)
}

fn tiere(raw: &GString, now: i64) -> Tiere {
    haustier::lesen(&value(raw), now)
}

fn encode(value: &Value) -> GString {
    GString::from(&value.to_string())
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct PetNative;

#[godot_api]
impl PetNative {
    /// All kinds as JSON (`haustiere.json`).
    #[func]
    fn kinds() -> GString {
        encode(&json!(*ARTEN))
    }

    /// The validated section `tiere`.
    #[func]
    fn sanitize(raw: GString, now: i64) -> GString {
        encode(&json!(tiere(&raw, now)))
    }

    /// Settled values with mood and kind data, for the owner's screens.
    #[func]
    fn view(raw: GString, now: i64) -> GString {
        encode(&haustier::ansicht(&tiere(&raw, now), now))
    }

    /// The pet along as others see it ({art, fell, name}); "null" without one.
    #[func]
    fn shown(raw: GString, now: i64) -> GString {
        encode(&haustier::gezeigt(&tiere(&raw, now)))
    }

    /// The pets for the phone app (`haustier_stand.tiere`).
    #[func]
    fn phone(raw: GString, life: GString, now: i64) -> GString {
        let leben = lesen(&value(&life), now);
        encode(&handy::fuer_handy(&tiere(&raw, now), &leben, now))
    }

    /// Runs `action` on pet `id`; `wish` is JSON {art, name, fell, gegenstand} as needed.
    /// Returns {tiere, leben (only if the inventory changed), kosten, fehler, gezeigt}.
    #[func]
    fn act(
        raw: GString,
        life: GString,
        action: GString,
        id: GString,
        wish: GString,
        now: i64,
    ) -> GString {
        let mut t = tiere(&raw, now);
        let mut leben = lesen(&value(&life), now);
        let before_life = leben.clone();
        let w = value(&wish);
        let text = |k: &str| w.get(k).and_then(Value::as_str).unwrap_or("").to_string();
        let id = id.to_string();
        let mut kosten = 0;
        let result = match action.to_string().as_str() {
            "adoptieren" => {
                let fell = w.get("fell").and_then(Value::as_f64).unwrap_or(-1.0);
                let fell = if fell >= 0.0 {
                    fell as usize
                } else {
                    usize::MAX
                };
                aktion::adoptieren(&mut t, &mut leben, &text("art"), &text("name"), fell, now)
                    .map(|preis| kosten = preis)
            }
            "umbenennen" => aktion::umbenennen(&mut t, &id, &text("name"), now),
            "abgeben" => aktion::abgeben(&mut t, &id),
            "mitnehmen" => aktion::mitnehmen(&mut t, &leben, &id, now),
            "dalassen" => aktion::dalassen(&mut t, &id, now),
            "streicheln" => aktion::streicheln(&mut t, &id, now),
            "fuettern" => aktion::fuettern(&mut t, &mut leben, &id, &text("gegenstand"), now),
            // The phone's actions (`haustier_handy.rs`): `handy_fuettern`, `handy_umbenennen`, …
            a if a.starts_with("handy_") => {
                handy::aendern(&mut t, &mut leben, &id, &a[6..], &text("wert"), now)
            }
            _ => Err(aktion::UNBEKANNT),
        };
        let fehler = result.err().unwrap_or("");
        let mut out = json!({
            "tiere": t,
            "kosten": if fehler.is_empty() { kosten } else { 0 },
            "fehler": fehler,
            "gezeigt": haustier::gezeigt(&t),
        });
        if fehler.is_empty() && leben != before_life {
            out["leben"] = json!(leben);
        }
        encode(&out)
    }
}
