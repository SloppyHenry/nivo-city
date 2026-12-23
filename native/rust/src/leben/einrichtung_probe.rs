//! Dry run of furnishing actions for the editor preview: the same rules as `anwenden`,
//! on a copy of one apartment state, so the client never rebuilds a rule in GDScript.

use serde_json::{Value, json};

use super::einrichtung;

/// Outcome of a dry run: first error (if any), summed cost and refund.
#[derive(Debug, Default, PartialEq)]
pub struct Probe {
    pub fehler: String,
    pub kosten: i64,
    pub erstattung: i64,
    /// Wallpapers, floors and ceilings afterwards.
    pub flaechen: Value,
}

/// Applies `aktionen` (one action or an array) in order to a copy of `stand` with cash `bar`
/// and the player's storage `lager` (stored pieces are placed for free).
/// Stops at the first refused action; cash changes between the steps like on the server.
pub fn probieren(stand: &Value, aktionen: &Value, bar: i64, lager: &Value) -> Probe {
    let typ = stand
        .get("typ")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_string();
    let mut w = einrichtung::lesen(
        &json!({ "eintraege": { "probe": stand }, "lager": { "probe": lager } }),
    );
    let list: Vec<&Value> = match aktionen.as_array() {
        Some(arr) => arr.iter().collect(),
        None => vec![aktionen],
    };
    let mut out = Probe::default();
    let mut cash = bar;
    for a in list {
        match einrichtung::anwenden(&mut w, "probe", &typ, a, cash) {
            Ok(res) => {
                out.kosten += res.kosten;
                out.erstattung += res.erstattung;
                cash = cash - res.kosten + res.erstattung;
                out.flaechen = super::einrichtung_flaechen::auszug(&res.stand);
            }
            Err(e) => {
                out.fehler = e.to_string();
                break;
            }
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn start() -> Value {
        json!(einrichtung::standard_stand("innen/wohnen/einzimmer"))
    }

    #[test]
    fn free_spot_passes_and_costs_the_price() {
        let a = json!({"art": "setzen", "teil": "stuhl_billig", "x": -0.9, "z": 1.0, "rot": 0});
        let p = probieren(&start(), &a, 1000, &Value::Null);
        assert_eq!(p.fehler, "");
        assert_eq!(p.kosten, 15);
    }

    #[test]
    fn money_and_overlap_are_refused_with_reason() {
        let a = json!({"art": "setzen", "teil": "stuhl_billig", "x": -0.9, "z": 1.0, "rot": 0});
        assert_eq!(
            probieren(&start(), &a, 3, &Value::Null).fehler,
            "Dafür reicht dein Bargeld nicht"
        );
        let two = json!([a, a]);
        assert_eq!(
            probieren(&start(), &two, 1000, &Value::Null).fehler,
            "Dort steht schon etwas"
        );
    }

    #[test]
    fn several_actions_sum_up_and_the_state_is_untouched() {
        let st = start();
        let before = st.clone();
        let a = json!([
            {"art": "setzen", "teil": "stuhl_billig", "x": -0.9, "z": 1.0, "rot": 0},
            {"art": "entfernen", "uid": "m1"}
        ]);
        let p = probieren(&st, &a, 1000, &Value::Null);
        assert_eq!(p.fehler, "");
        assert_eq!(p.kosten, 15);
        assert!(p.erstattung >= 0);
        assert_eq!(st, before);
    }
}
