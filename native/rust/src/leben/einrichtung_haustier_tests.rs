use super::*;
use crate::leben::einrichtung::{self as e, Wohnungen};
use serde_json::json;

const TYP: &str = "innen/wohnen/loft";

fn tiere(launen: &[(&str, &str)]) -> Value {
    json!({"liste": launen.iter().map(|(o, l)| json!({"ort": o, "laune": l})).collect::<Vec<_>>()})
}

fn tipp(v: &Value, wort: &str) -> bool {
    v["tipps"]
        .as_array()
        .unwrap()
        .iter()
        .any(|t| t.as_str().unwrap().contains(wort))
}

#[test]
fn cared_for_pets_at_home_add_a_few_points_and_the_effects_follow() {
    assert_eq!(punkte(&tiere(&[("daheim", "froh")])), 2);
    let drei = tiere(&[("daheim", "froh"), ("daheim", "froh"), ("daheim", "froh")]);
    assert_eq!(punkte(&drei), MAX_PUNKTE);
    assert_eq!(
        punkte(&tiere(&[("daheim", "hungrig"), ("dabei", "froh")])),
        0
    );
    let mut w = Wohnungen::default();
    let st = e::sicherstellen(&mut w, "a", TYP).clone();
    let mut v = wert::mit_besuch(&st);
    let alt = v["gesamt"].as_i64().unwrap();
    mit_tieren(&mut v, &tiere(&[("daheim", "froh")]));
    assert_eq!(v["gesamt"].as_i64().unwrap(), alt + 2);
    assert_eq!(v["wirkung"], wert::wirkung(alt + 2));
    assert_eq!(
        v["teile"].as_array().unwrap().last().unwrap()["id"],
        "haustier"
    );
}

#[test]
fn tips_say_what_to_do_and_the_value_never_passes_100() {
    let mut w = Wohnungen::default();
    let st = e::sicherstellen(&mut w, "a", TYP).clone();
    let mut v = wert::mit_besuch(&st);
    mit_tieren(&mut v, &tiere(&[]));
    assert!(tipp(&v, "Haustier"));
    let mut v = wert::mit_besuch(&st);
    mit_tieren(&mut v, &tiere(&[("daheim", "hungrig")]));
    assert!(tipp(&v, "Füttere"));
    let mut v = json!({"gesamt": 99, "teile": [], "tipps": []});
    mit_tieren(&mut v, &tiere(&[("daheim", "froh"), ("daheim", "froh")]));
    assert_eq!(v["gesamt"], 100);
}

#[test]
fn spots_keep_clear_of_furniture_and_each_other() {
    let mut w = Wohnungen::default();
    let st = e::sicherstellen(&mut w, "a", TYP);
    st.moebel.clear();
    st.waende.clear();
    let a = json!({"art": "setzen", "teil": "sofa_3sitzer_grau", "x": 0.0, "z": 0.0, "rot": 0});
    let st = e::anwenden(&mut w, "a", TYP, &a, 99_999).unwrap().stand;
    let spots = plaetze(&st, 3);
    assert_eq!(spots.len(), 3);
    let hind = hindernisse(&st);
    for p in &spots {
        assert!(frei(*p, &hind), "{p:?} stands free");
    }
    for (i, p) in spots.iter().enumerate() {
        for q in &spots[i + 1..] {
            assert!((p[0] - q[0]).hypot(p[1] - q[1]) >= ZWISCHEN);
        }
    }
    assert_eq!(plaetze(&st, 3), spots, "deterministic");
    assert!(plaetze(&st, 0).is_empty());
}

#[test]
fn a_crammed_room_has_fewer_spots_instead_of_spots_inside_furniture() {
    let mut w = Wohnungen::default();
    let st = e::sicherstellen(&mut w, "a", TYP);
    st.moebel.clear();
    let mut x = -3.0;
    while x < 3.0 {
        let a = json!({"art": "setzen", "teil": "sofa_3sitzer_grau", "x": x, "z": 0.0, "rot": 0});
        let _ = e::anwenden(&mut w, "a", TYP, &a, 999_999);
        x += 1.6;
    }
    let st = w.eintraege["a"].clone();
    let hind = hindernisse(&st);
    assert!(!st.moebel.is_empty());
    for p in plaetze(&st, 3) {
        assert!(frei(p, &hind));
    }
}
