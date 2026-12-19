use super::*;
use crate::leben::einrichtung::{self as e, Wohnungen};
use serde_json::json;

const TYP: &str = "innen/wohnen/loft";

fn kauf(tag: i64, teil: &str) -> Value {
    json!({"art": "tageskauf", "teil": teil, "tag": tag})
}

#[test]
fn the_offer_changes_with_the_day_and_starts_with_a_rare_piece() {
    let a = tagesangebot(100);
    assert_eq!(a.len(), ANZAHL);
    assert_eq!(a, tagesangebot(100), "same day, same offer");
    assert!(angebot::angebot(&a[0]).unwrap().selten);
    assert!(
        (101..130).any(|t| tagesangebot(t) != a),
        "other days differ"
    );
    let mut unique = a.clone();
    unique.dedup();
    assert_eq!(unique.len(), a.len());
}

#[test]
fn buying_takes_the_reduced_price_once_per_piece_and_day() {
    let mut w = Wohnungen::default();
    let teil = tagesangebot(7)[1].clone();
    let preis = tagespreis(&teil).unwrap();
    assert!(preis < angebot::angebot(&teil).unwrap().preis);
    let r = e::anwenden(&mut w, "a", TYP, &kauf(7, &teil), 10_000).unwrap();
    assert_eq!(r.kosten, preis);
    assert_eq!(lager::bestand(&r.lager, &teil), 1);
    assert_eq!(
        e::anwenden(&mut w, "a", TYP, &kauf(7, &teil), 10_000).err(),
        Some("Das hast du heute schon gekauft")
    );
    assert!(
        e::anwenden(&mut w, "a", TYP, &kauf(8, &teil), 10_000).is_ok()
            || !tagesangebot(8).contains(&teil)
    );
}

#[test]
fn only_todays_offer_and_enough_cash_work_and_nothing_is_kept_on_errors() {
    let mut w = Wohnungen::default();
    let teil = tagesangebot(7)[0].clone();
    assert_eq!(
        e::anwenden(&mut w, "a", TYP, &kauf(7, "sofa_schrott"), 99_999).err(),
        Some("Das ist heute nicht im Angebot")
    );
    assert_eq!(
        e::anwenden(&mut w, "a", TYP, &kauf(7, &teil), 1).err(),
        Some("Dafür reicht dein Bargeld nicht")
    );
    assert!(w.lager.get("a").is_none_or(|l| l.is_empty()));
    assert!(
        w.tageskauf.is_empty(),
        "a failed purchase is not remembered"
    );
    assert!(e::anwenden(&mut w, "a", TYP, &kauf(-1, &teil), 99_999).is_err());
}

#[test]
fn reward_pieces_arrive_with_the_goal_once_and_the_overview_counts_them() {
    let mut w = Wohnungen::default();
    e::sicherstellen(&mut w, "a", TYP).moebel.clear();
    let before = uebersicht(&w, "a", 5);
    let tr = before["trophaeen"].as_array().unwrap();
    assert!(!tr.is_empty() && tr.iter().all(|t| t["erreicht"] == false));
    let mut goals = Vec::new();
    for (i, teil) in ["sofa_3sitzer_grau", "stehlampe_bogen", "pflanze_monstera"]
        .iter()
        .enumerate()
    {
        let a =
            json!({"art": "setzen", "teil": teil, "x": -2.0 + i as f64 * 1.6, "z": 1.5, "rot": 0});
        let r = e::anwenden(&mut w, "a", TYP, &a, 99_999).expect(teil);
        goals.extend(r.ziele);
    }
    let cosy = goals
        .iter()
        .find(|z| z["id"] == "gemuetlich")
        .expect("goal reached");
    assert_eq!(cosy["stueck"], "lampe_planeten_mobile");
    assert_eq!(lager::bestand(&w.lager["a"], "lampe_planeten_mobile"), 1);
    // Once only: placing more does not deliver it again.
    let more = json!({"art": "setzen", "teil": "pflanze_monstera", "x": 1.5, "z": -1.0, "rot": 0});
    let r = e::anwenden(&mut w, "a", TYP, &more, 99_999).unwrap();
    assert!(r.ziele.iter().all(|z| z["id"] != "gemuetlich"));
    assert_eq!(lager::bestand(&r.lager, "lampe_planeten_mobile"), 1);
    let after = uebersicht(&w, "a", 5);
    assert!(after["besessen"].as_u64().unwrap() > before["besessen"].as_u64().unwrap());
    assert_eq!(after["tagesangebot"].as_array().unwrap().len(), ANZAHL);
    assert!(
        after["trophaeen"]
            .as_array()
            .unwrap()
            .iter()
            .any(|t| t["erreicht"] == true)
    );
}

#[test]
fn stored_purchases_are_sanitized() {
    let k = lesen(Some(
        &json!({"a": {"tag": 3, "teile": ["x", "y", "z", "w"]}, "b": {"tag": -4}, "c": {"tag": 5.0, "teile": ["q"]}, "": {"tag": 1}}),
    ));
    assert_eq!(k.len(), 2);
    assert_eq!(k["c"].tag, 5, "whole numbers written as floats count");
    assert_eq!(k["a"].teile.len(), ANZAHL);
}
