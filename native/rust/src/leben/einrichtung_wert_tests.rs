use super::*;
use crate::leben::einrichtung::{self, Wohnungen};
use crate::leben::einrichtung_ziele as ziele;
use serde_json::json;

const TYP: &str = "innen/wohnen/loft";

fn leer() -> Wohnungen {
    let mut w = Wohnungen::default();
    let st = einrichtung::sicherstellen(&mut w, "a", TYP);
    st.moebel.clear();
    st.waende.clear();
    w
}

fn setzen(w: &mut Wohnungen, teil: &str, x: f64, z: f64) -> einrichtung::Ergebnis {
    let a = json!({"art": "setzen", "teil": teil, "x": x, "z": z, "ort": "auto"});
    einrichtung::anwenden(w, "a", TYP, &a, 1_000_000).expect(teil)
}

#[test]
fn empty_room_is_low_and_says_what_is_missing() {
    let w = leer();
    let v = wohnwert(&w.eintraege["a"], 0);
    assert!(v["gesamt"].as_i64().unwrap() <= 20, "{v}");
    let tipps: Vec<&str> = v["tipps"]
        .as_array()
        .unwrap()
        .iter()
        .filter_map(Value::as_str)
        .collect();
    assert!(tipps.contains(&"Es fehlt eine Lampe"));
    assert!(tipps.contains(&"Es fehlt ein Bett"));
    assert_eq!(stufe(10), "Spelunke");
}

#[test]
fn variety_light_and_worth_raise_it_and_crowding_lowers_room() {
    let mut w = leer();
    let vor = gesamt(&w.eintraege["a"], 0);
    setzen(&mut w, "bett_doppel", -2.0, -2.0);
    setzen(&mut w, "sofa_luxus_lounge", 1.5, 1.5);
    let r = setzen(&mut w, "stehlampe_bogen", -0.5, 1.5);
    let v = wohnwert(&r.stand, 0);
    assert!(v["gesamt"].as_i64().unwrap() > vor + 15, "{v}");
    let licht = &v["teile"][2];
    assert!(licht["punkte"].as_i64().unwrap() > 0);
    let mit_besuch = gesamt(&r.stand, 50);
    assert_eq!(mit_besuch, v["gesamt"].as_i64().unwrap() + BEWERTUNG_MAX);
}

#[test]
fn goals_pay_once_and_starter_pieces_do_not_count() {
    let mut w = Wohnungen::default();
    einrichtung::sicherstellen(&mut w, "a", TYP);
    let st = w.eintraege["a"].clone();
    assert!(
        !ziele::erfuellt(&st).contains(&"erste_kueche"),
        "starter kitchen"
    );
    let r = setzen(&mut w, "kuehlschrank", -0.5, 0.5);
    let ids: Vec<&str> = r.ziele.iter().filter_map(|z| z["id"].as_str()).collect();
    assert!(ids.contains(&"erste_kueche"), "{:?}", r.ziele);
    let r = setzen(&mut w, "pflanze_ficus", 0.8, 0.5);
    assert!(
        r.ziele.iter().all(|z| z["id"] != "erste_kueche"),
        "only once"
    );
    let back = einrichtung::lesen(&json!(w));
    assert!(
        back.ziele["a"].contains(&"erste_kueche".to_string()),
        "stored"
    );
}

#[test]
fn effects_grow_with_the_value() {
    assert!(erholung(80).0 > erholung(10).0 && erholung(80).1 > erholung(10).1);
    assert_eq!(aufschlag(100), 20);
    assert_eq!(aufschlag(0), 0);
    assert!(besuch_ruf(90) > besuch_ruf(0));
    assert_eq!(stufe(85), "Traumwohnung");
}

#[test]
fn the_starter_spilunke_is_a_low_bude() {
    let mut w = Wohnungen::default();
    let st = einrichtung::sicherstellen(&mut w, "a", "innen/wohnen/einzimmer").clone();
    let g = gesamt(&st, 0);
    assert!((15..45).contains(&g), "starter value {g}");
}

#[test]
fn the_piece_of_a_goal_comes_into_a_full_storage_too() {
    use crate::leben::moebel_lager as lager;
    let mut w = leer();
    let full = w.lager.entry("a".to_string()).or_default();
    for i in 0..lager::MAX_POSTEN {
        lager::einlagern_vom_umzug(full, &format!("piece_{i}"), "standard", 1);
    }
    setzen(&mut w, "sofa_luxus_lounge", 1.5, 1.5);
    setzen(&mut w, "stehlampe_bogen", -0.5, 1.5);
    let r = setzen(&mut w, "pflanze_ficus", 0.8, -1.5);
    assert!(
        r.ziele.iter().any(|z| z["id"] == "gemuetlich"),
        "{:?}",
        r.ziele
    );
    assert_eq!(lager::bestand(&r.lager, "lampe_planeten_mobile"), 1);
    let back = einrichtung::lesen(&json!(w));
    assert_eq!(
        lager::bestand(&back.lager["a"], "lampe_planeten_mobile"),
        1,
        "stored"
    );
}
