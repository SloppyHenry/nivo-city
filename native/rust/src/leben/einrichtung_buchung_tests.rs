//! Tests of `einrichtung_buchung.rs` (taking back the last deals).

use serde_json::{Value, json};

use super::super::einrichtung::{self, Wohnungen};

const TYP: &str = "innen/wohnen/loft";

fn tun(w: &mut Wohnungen, a: Value, bar: i64) -> Result<einrichtung::Ergebnis, &'static str> {
    einrichtung::anwenden(w, "a", TYP, &a, bar)
}

fn neu() -> Wohnungen {
    let mut w = Wohnungen::default();
    einrichtung::sicherstellen(&mut w, "a", TYP).moebel.clear();
    w
}

#[test]
fn taking_back_a_purchase_refunds_the_full_price() {
    let mut w = neu();
    let r = tun(
        &mut w,
        json!({"art": "setzen", "teil": "sofa_solide", "x": 0.0, "z": 1.0}),
        5000,
    )
    .unwrap();
    let uid = r.stand.moebel.last().unwrap().uid.clone();
    assert_eq!(r.kosten, 180);
    let back = tun(&mut w, json!({"art": "zuruecknehmen", "ziel": uid}), 0).unwrap();
    assert_eq!((back.kosten, back.erstattung), (0, 180));
    assert!(back.stand.moebel.is_empty());
    assert!(back.stand.buchungen.is_empty());
}

#[test]
fn only_the_last_deal_and_only_with_its_target() {
    let mut w = neu();
    tun(
        &mut w,
        json!({"art": "setzen", "teil": "sofa_solide", "x": 0.0, "z": 1.0}),
        5000,
    )
    .unwrap();
    let r = tun(
        &mut w,
        json!({"art": "setzen", "teil": "stuhl_holz", "x": 2.0, "z": 1.0}),
        5000,
    )
    .unwrap();
    let first = r.stand.moebel[0].uid.clone();
    let wrong = tun(&mut w, json!({"art": "zuruecknehmen", "ziel": first}), 0);
    assert_eq!(wrong.unwrap_err(), "Das lässt sich nicht mehr zurücknehmen");
    let none = tun(&mut w, json!({"art": "zuruecknehmen"}), 0);
    assert!(none.is_err());
}

#[test]
fn taking_back_a_sale_costs_what_it_brought_and_restores_the_uid() {
    let mut w = neu();
    let r = tun(
        &mut w,
        json!({"art": "setzen", "teil": "sofa_solide", "x": 0.0, "z": 1.0}),
        5000,
    )
    .unwrap();
    let uid = r.stand.moebel[0].uid.clone();
    let sold = tun(&mut w, json!({"art": "entfernen", "uid": uid}), 0).unwrap();
    assert_eq!(sold.erstattung, 126);
    let poor = tun(&mut w, json!({"art": "zuruecknehmen", "ziel": uid}), 10);
    assert_eq!(poor.unwrap_err(), "Dafür reicht dein Bargeld nicht");
    let back = tun(&mut w, json!({"art": "zuruecknehmen", "ziel": uid}), 1000).unwrap();
    assert_eq!((back.kosten, back.erstattung), (126, 0));
    assert_eq!(back.stand.moebel[0].uid, uid);
    // and then the purchase below it, in full
    let first = tun(&mut w, json!({"art": "zuruecknehmen", "ziel": uid}), 0).unwrap();
    assert_eq!(first.erstattung, 180);
}

#[test]
fn stack_read_back_from_godot_json_keeps_the_money() {
    // Godot's JSON turns every number into a float ("180.0").
    let mut w = neu();
    let r = tun(
        &mut w,
        json!({"art": "setzen", "teil": "sofa_solide", "x": 0.0, "z": 1.0}),
        5000,
    )
    .unwrap();
    let uid = r.stand.moebel[0].uid.clone();
    let text = serde_json::to_string(&w)
        .unwrap()
        .replace("\"betrag\":180", "\"betrag\":180.0");
    assert!(text.contains("180.0"));
    let mut again = einrichtung::lesen(&serde_json::from_str(&text).unwrap());
    let back = tun(&mut again, json!({"art": "zuruecknehmen", "ziel": uid}), 0).unwrap();
    assert_eq!(back.erstattung, 180);
}

#[test]
fn surfaces_walls_and_stored_stack_round_trip() {
    let mut w = neu();
    let r = tun(
        &mut w,
        json!({"art": "oberflaeche", "oberflaeche": "boden_parkett"}),
        5000,
    )
    .unwrap();
    let alt = einrichtung::standard_stand(TYP).boden;
    let back = tun(
        &mut w,
        json!({"art": "zuruecknehmen", "ziel": "oberflaeche:boden"}),
        0,
    )
    .unwrap();
    assert_eq!(back.erstattung, r.kosten);
    assert_eq!(back.stand.boden, alt);
    let wall = json!({"art": "wand_bauen", "wand_art": "voll", "x0": -1.0, "z0": 0.0, "x1": 1.0, "z1": 0.0});
    let r = tun(&mut w, wall, 5000).unwrap();
    let wuid = r.stand.waende.last().unwrap().uid.clone();
    tun(&mut w, json!({"art": "wand_entfernen", "uid": wuid}), 0).unwrap();
    let text = serde_json::to_value(&w).unwrap();
    let mut again = einrichtung::lesen(&text);
    assert_eq!(again.eintraege["a"].buchungen.len(), 2);
    let back = tun(
        &mut again,
        json!({"art": "zuruecknehmen", "ziel": wuid}),
        1000,
    )
    .unwrap();
    assert!(back.stand.waende.iter().any(|x| x.uid == wuid));
}

#[test]
fn closing_the_editor_ends_taking_back_without_a_new_revision() {
    let mut w = neu();
    let r = tun(
        &mut w,
        json!({"art": "setzen", "teil": "sofa_solide", "x": 0.0, "z": 1.0}),
        5000,
    )
    .unwrap();
    let uid = r.stand.moebel[0].uid.clone();
    let end = tun(&mut w, json!({"art": "sitzung_ende"}), 0).unwrap();
    assert!(end.stand.buchungen.is_empty());
    assert_eq!(end.stand.rev, r.stand.rev);
    assert_eq!((end.kosten, end.erstattung), (0, 0));
    let late = tun(&mut w, json!({"art": "zuruecknehmen", "ziel": uid}), 0);
    assert_eq!(late.unwrap_err(), "Nichts mehr zum Zurücknehmen");
}
