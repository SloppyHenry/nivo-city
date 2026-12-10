//! Godot binding of the order market (`markt.rs`): JSON text in, JSON text out.

use godot::prelude::*;
use serde_json::{Value, json};

use super::markt::{self, Markt};

fn value(raw: &GString) -> Value {
    serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null)
}

fn parse(raw: &GString) -> Markt {
    markt::lesen(&value(raw))
}

fn encode(value: &Value) -> GString {
    GString::from(&value.to_string())
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct MarketNative;

#[godot_api]
impl MarketNative {
    /// The validated market; "" gives an empty one.
    #[func]
    fn sanitize(raw: GString) -> GString {
        encode(&json!(parse(&raw)))
    }

    /// `{"markt", "auftrag", "gebuehr", "fehler"}`. On success take `lohn` from the cash into
    /// escrow and `gebuehr` as fee before keeping the market.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn post(
        raw: GString,
        from: GString,
        title: GString,
        text: GString,
        kind: GString,
        pay: i64,
        days: i64,
        cash: i64,
        now: i64,
    ) -> GString {
        let mut m = parse(&raw);
        let result = markt::einstellen(
            &mut m,
            &from.to_string(),
            &title.to_string(),
            &text.to_string(),
            &kind.to_string(),
            pay,
            days,
            cash,
            now,
        );
        match result {
            Ok(order) => encode(&json!({
                "markt": m,
                "auftrag": order,
                "gebuehr": markt::EINSTELL_GEBUEHR,
                "fehler": ""
            })),
            Err(error) => encode(&json!({"markt": m, "auftrag": null, "fehler": error})),
        }
    }

    /// `{"markt", "folgen", "fehler"}`; `action` is one of `annehmen`, `zurueckgeben`, `melden`,
    /// `bestaetigen`, `ablehnen`, `zurueckziehen`.
    #[func]
    fn act(raw: GString, order: GString, action: GString, who: GString, now: i64) -> GString {
        let mut m = parse(&raw);
        let id = order.to_string();
        match markt::aendern(&mut m, &id, &action.to_string(), &who.to_string(), now) {
            Ok(folgen) => encode(&json!({"markt": m, "folgen": folgen, "fehler": ""})),
            Err(error) => encode(&json!({"markt": m, "folgen": [], "fehler": error})),
        }
    }

    /// Settles deadlines: `{"markt", "folgen"}`.
    #[func]
    fn settle(raw: GString, now: i64) -> GString {
        let mut m = parse(&raw);
        let folgen = markt::aufraeumen(&mut m, now);
        encode(&json!({"markt": m, "folgen": folgen}))
    }

    /// The orders `who` sees.
    #[func]
    fn view(raw: GString, who: GString) -> GString {
        encode(&json!(markt::sicht(&parse(&raw), &who.to_string())))
    }
}
