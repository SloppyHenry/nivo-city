//! The pets as the phone app (NivOS "Haustiere") shows and changes them. The app may feed,
//! rename and move a pet between home and along; petting stays in the game. Everything runs
//! through the game's own rules (`haustier_aktion.rs`): which actions are possible is found by
//! trying them on a copy, so there is no second set of rules.

use serde_json::{Value, json};

use super::Leben;
use super::haustier::{self, Ort, Tiere, VOLL, ZUNEIGUNG_STUNDEN};
use super::haustier_aktion::{self as aktion, FUTTER, LECKERLI};
use super::inventar;

/// Refusal for actions the app may not do.
pub const NUR_IM_SPIEL: &str = "Das geht nur im Spiel";
pub const AUFENTHALT_TEXT: &str = "Aufenthalt: daheim oder dabei";

/// Runs a phone action on pet `id`: `fuettern` (`wert` = item, default food), `umbenennen`
/// (`wert` = name) or `aufenthalt` (`wert` = `daheim` / `dabei`).
pub fn aendern(
    tiere: &mut Tiere,
    leben: &mut Leben,
    id: &str,
    was: &str,
    wert: &str,
    jetzt: i64,
) -> Result<(), &'static str> {
    match was {
        "fuettern" => {
            let item = if wert.is_empty() { FUTTER } else { wert };
            aktion::fuettern(tiere, leben, id, item, jetzt)
        }
        "umbenennen" => aktion::umbenennen(tiere, id, wert, jetzt),
        "aufenthalt" => match wert {
            "dabei" => aktion::mitnehmen(tiere, leben, id, jetzt),
            "daheim" => aktion::dalassen(tiere, id, jetzt),
            _ => Err(AUFENTHALT_TEXT),
        },
        _ => Err(NUR_IM_SPIEL),
    }
}

/// Whether `was` with `wert` would be accepted now (tried on copies).
fn geht(tiere: &Tiere, leben: &Leben, id: &str, was: &str, wert: &str, jetzt: i64) -> bool {
    aendern(&mut tiere.clone(), &mut leben.clone(), id, was, wert, jetzt).is_ok()
}

/// `haustier_stand.tiere`: every own pet with settled needs at `zeit`, the rates the app may
/// count on with until the next update, and the actions possible now.
pub fn fuer_handy(tiere: &Tiere, leben: &Leben, jetzt: i64) -> Value {
    let mut jetzt_tiere = tiere.clone();
    haustier::alle_abrechnen(&mut jetzt_tiere, jetzt);
    let liste: Vec<Value> = jetzt_tiere
        .liste
        .iter()
        .map(|t| {
            let def = t.def();
            let futter: Vec<&str> = [FUTTER, LECKERLI]
                .into_iter()
                .filter(|g| geht(tiere, leben, &t.id, "fuettern", g, jetzt))
                .collect();
            let anders = if t.ort == Ort::Dabei {
                "daheim"
            } else {
                "dabei"
            };
            let mut aktionen = vec!["umbenennen"];
            if !futter.is_empty() {
                aktionen.push("fuettern");
            }
            if geht(tiere, leben, &t.id, "aufenthalt", anders, jetzt) {
                aktionen.push("aufenthalt");
            }
            json!({
                "id": t.id,
                "art": t.art,
                "art_name": def.name,
                "name": t.name,
                "fell": def.felle.get(t.fell),
                "aufenthalt": t.ort,
                "wohnt_in_wohnung": def.wohnung,
                "mitnahme": def.mitnahme,
                "hunger": runden(t.hunger),
                "zuneigung": runden(t.zuneigung),
                "laune": haustier::laune(t),
                "hunger_pro_stunde": runden(VOLL / def.satt_stunden.max(1) as f64),
                "zuneigung_pro_stunde": if t.ort == Ort::Daheim {
                    runden(-VOLL / ZUNEIGUNG_STUNDEN as f64)
                } else {
                    0.0
                },
                "seit": t.seit,
                "aktionen": aktionen,
                "futter": futter,
            })
        })
        .collect();
    json!({
        "zeit": jetzt,
        "liste": liste,
        "max": haustier::MAX_TIERE,
        "vorrat": {
            FUTTER: inventar::anzahl(leben, FUTTER),
            LECKERLI: inventar::anzahl(leben, LECKERLI),
        },
    })
}

fn runden(x: f64) -> f64 {
    (x * 10.0).round() / 10.0
}

#[cfg(test)]
mod tests {
    use super::*;

    const T0: i64 = 1_800_000_000;

    fn mit_hund() -> (Tiere, Leben) {
        let (mut t, mut l) = (Tiere::default(), Leben::neu(T0));
        aktion::adoptieren(&mut t, &mut l, "hund", "Bello", 0, T0).unwrap();
        aktion::adoptieren(&mut t, &mut l, "esel", "Grauchen", 0, T0).unwrap();
        (t, l)
    }

    #[test]
    fn the_app_sees_settled_values_rates_and_actions() {
        let (t, l) = mit_hund();
        let h = fuer_handy(&t, &l, T0 + 3600);
        assert_eq!(h["zeit"], T0 + 3600);
        let bello = &h["liste"][0];
        assert_eq!(bello["name"], "Bello");
        assert_eq!(bello["aufenthalt"], "daheim");
        assert_eq!(bello["hunger"], 30.0);
        assert_eq!(bello["hunger_pro_stunde"], 10.0);
        assert_eq!(
            bello["aktionen"],
            json!(["umbenennen", "fuettern", "aufenthalt"])
        );
        assert_eq!(bello["futter"], json!(["tierfutter"]));
        assert_eq!(h["vorrat"]["tierfutter"], 4);
        assert_eq!(h["liste"][1]["wohnt_in_wohnung"], false);
    }

    #[test]
    fn phone_actions_follow_the_game_rules() {
        let (mut t, mut l) = mit_hund();
        aendern(&mut t, &mut l, "t1", "fuettern", "", T0).unwrap();
        assert_eq!(inventar::anzahl(&l, FUTTER), 3);
        let satt = aendern(&mut t, &mut l, "t1", "fuettern", "", T0);
        assert_eq!(satt, Err(aktion::SATT_TEXT));
        aendern(&mut t, &mut l, "t1", "umbenennen", "Rex", T0).unwrap();
        aendern(&mut t, &mut l, "t2", "aufenthalt", "dabei", T0).unwrap();
        assert_eq!(t.dabei().unwrap().id, "t2");
        let h = fuer_handy(&t, &l, T0);
        assert_eq!(h["liste"][0]["name"], "Rex");
        assert_eq!(h["liste"][0]["futter"], json!([]), "full and no treats");
        assert_eq!(h["liste"][1]["zuneigung_pro_stunde"], 0.0);
        let streicheln = aendern(&mut t, &mut l, "t1", "streicheln", "", T0);
        assert_eq!(streicheln, Err(NUR_IM_SPIEL));
        let wohin = aendern(&mut t, &mut l, "t1", "aufenthalt", "mond", T0);
        assert_eq!(wohin, Err(AUFENTHALT_TEXT));
    }

    #[test]
    fn without_a_leash_the_dog_cannot_go_out() {
        let (t, mut l) = mit_hund();
        inventar::wegwerfen(&mut l, aktion::LEINE, 1).unwrap();
        let h = fuer_handy(&t, &l, T0);
        assert_eq!(h["liste"][0]["aktionen"], json!(["umbenennen", "fuettern"]));
    }
}
