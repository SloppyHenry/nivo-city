use serde_json::json;

use super::super::Leben;
use super::super::haustier_aktion::{self as aktion, FUTTER, LECKERLI, LEINE};
use super::super::inventar;
use super::*;

const T0: i64 = 1_800_000_000;
const STUNDE: i64 = 3600;

fn adopt(tiere: &mut Tiere, leben: &mut Leben, art: &str, name: &str) -> i64 {
    aktion::adoptieren(tiere, leben, art, name, 0, T0).expect("adoption works")
}

#[test]
fn every_kind_is_complete() {
    let ids: Vec<&str> = ARTEN.iter().map(|a| a.id.as_str()).collect();
    assert_eq!(ids, ["hund", "katze", "maus", "esel", "igel"]);
    for a in ARTEN.iter() {
        assert!(
            a.preis > 0 && a.satt_stunden > 0 && !a.felle.is_empty(),
            "{}",
            a.id
        );
    }
    assert!(!art("esel").unwrap().wohnung);
    assert_eq!(art("maus").unwrap().mitnahme, Mitnahme::Schulter);
    assert_eq!(art("igel").unwrap().mitnahme, Mitnahme::Frei);
    assert!(inventar::gegenstand(FUTTER).is_some() && inventar::gegenstand(LECKERLI).is_some());
}

#[test]
fn adoption_costs_the_fee_and_brings_leash_and_food() {
    let (mut t, mut l) = (Tiere::default(), Leben::neu(T0));
    assert_eq!(adopt(&mut t, &mut l, "hund", "Bello"), 450);
    assert_eq!(t.liste[0].id, "t1");
    assert_eq!(t.liste[0].ort, Ort::Daheim);
    assert_eq!(inventar::anzahl(&l, LEINE), 1);
    assert_eq!(inventar::anzahl(&l, FUTTER), 2);
    adopt(&mut t, &mut l, "katze", "Mia");
    assert_eq!(inventar::anzahl(&l, LEINE), 1, "one leash is enough");
}

#[test]
fn adoption_is_limited_and_checked() {
    let (mut t, mut l) = (Tiere::default(), Leben::neu(T0));
    let a = |t: &mut Tiere, l: &mut Leben, art: &str, name: &str, fell: usize| {
        aktion::adoptieren(t, l, art, name, fell, T0)
    };
    assert_eq!(
        a(&mut t, &mut l, "drache", "Fuchur", 0),
        Err(aktion::ART_UNBEKANNT)
    );
    assert_eq!(a(&mut t, &mut l, "igel", "", 0), Err(aktion::NAME_TEXT));
    assert_eq!(a(&mut t, &mut l, "igel", "<b>", 0), Err(aktion::NAME_TEXT));
    assert_eq!(
        a(&mut t, &mut l, "igel", "Stachel", 99),
        Err(aktion::FELL_TEXT)
    );
    for name in ["Eins", "Zwei", "Drei"] {
        a(&mut t, &mut l, "maus", name, 0).unwrap();
    }
    assert_eq!(a(&mut t, &mut l, "maus", "Vier", 0), Err(aktion::VOLL_TEXT));
    aktion::abgeben(&mut t, "t2").unwrap();
    a(&mut t, &mut l, "maus", "Vier", 0).unwrap();
    assert_eq!(t.liste[2].id, "t4", "ids are never reused");
}

#[test]
fn needs_are_settled_on_looking_not_ticking() {
    let (mut t, mut l) = (Tiere::default(), Leben::neu(T0));
    adopt(&mut t, &mut l, "hund", "Bello");
    let start = t.liste[0].clone();
    // Ten hours: a dog goes from 20 to 100 hunger in eight, affection drops by a third.
    let mut later = t.liste[0].clone();
    abrechnen(&mut later, T0 + 10 * STUNDE);
    assert_eq!(later.hunger, VOLL);
    assert!((later.zuneigung - (60.0 - 100.0 / 3.0)).abs() < 1e-6);
    assert_eq!(laune(&later), Laune::Hungrig);
    assert_eq!(
        t.liste[0], start,
        "looking at the view changes nothing stored"
    );
    let view = ansicht(&t, T0 + 10 * STUNDE);
    assert_eq!(view["liste"][0]["laune"], "hungrig");
    // Many small looks add up to the same as one big one.
    let mut steps = start.clone();
    for k in 1..=600 {
        abrechnen(&mut steps, T0 + k * 60);
    }
    assert!((steps.hunger - later.hunger).abs() < 1e-6);
}

#[test]
fn a_neglected_pet_is_sad_but_stays() {
    let (mut t, mut l) = (Tiere::default(), Leben::neu(T0));
    adopt(&mut t, &mut l, "katze", "Mia");
    let year = T0 + 365 * 24 * STUNDE;
    let view = ansicht(&t, year);
    assert_eq!(view["liste"].as_array().unwrap().len(), 1);
    assert_eq!(view["liste"][0]["zuneigung"], 0.0);
    aktion::streicheln(&mut t, "t1", year).unwrap();
    aktion::fuettern(&mut t, &mut l, "t1", FUTTER, year).unwrap();
    assert_eq!(t.liste[0].hunger, 40.0);
    assert_eq!(t.liste[0].zuneigung, 25.0);
}

#[test]
fn feeding_uses_the_inventory() {
    let (mut t, mut l) = (Tiere::default(), Leben::neu(T0));
    adopt(&mut t, &mut l, "igel", "Stachel");
    assert_eq!(
        aktion::fuettern(&mut t, &mut l, "t1", FUTTER, T0),
        Ok(()),
        "start hunger 20 is enough for a meal"
    );
    assert_eq!(
        aktion::fuettern(&mut t, &mut l, "t1", FUTTER, T0),
        Err(aktion::SATT_TEXT)
    );
    assert_eq!(inventar::anzahl(&l, FUTTER), 1);
    let fehlt = aktion::fuettern(&mut t, &mut l, "t1", LECKERLI, T0);
    assert_eq!(fehlt, Err("Das hast du nicht dabei"));
    inventar::erhalten(
        &mut l,
        &[inventar::Posten {
            id: LECKERLI.into(),
            anzahl: 3,
        }],
    )
    .unwrap();
    aktion::fuettern(&mut t, &mut l, "t1", LECKERLI, T0).unwrap();
    assert_eq!(inventar::anzahl(&l, LECKERLI), 2);
    assert_eq!(
        aktion::fuettern(&mut t, &mut l, "t1", "pommes", T0),
        Err(aktion::FUTTER_TEXT)
    );
}

#[test]
fn only_one_pet_goes_along_and_leash_kinds_need_a_leash() {
    let (mut t, mut l) = (Tiere::default(), Leben::neu(T0));
    adopt(&mut t, &mut l, "esel", "Grauchen");
    adopt(&mut t, &mut l, "maus", "Pieps");
    aktion::mitnehmen(&mut t, &l, "t1", T0).unwrap();
    assert_eq!(
        gezeigt(&t),
        json!({"art": "esel", "fell": "grau", "name": "Grauchen"})
    );
    aktion::mitnehmen(&mut t, &l, "t2", T0).unwrap();
    assert_eq!(t.liste[0].ort, Ort::Daheim);
    assert_eq!(t.dabei().unwrap().id, "t2");
    assert_eq!(
        aktion::mitnehmen(&mut t, &l, "t2", T0),
        Err(aktion::SCHON_DABEI)
    );
    inventar::wegwerfen(&mut l, LEINE, 1).unwrap();
    assert_eq!(
        aktion::mitnehmen(&mut t, &l, "t1", T0),
        Err(aktion::LEINE_TEXT)
    );
    aktion::dalassen(&mut t, "t2", T0).unwrap();
    assert_eq!(gezeigt(&t), serde_json::Value::Null);
}

#[test]
fn affection_only_fades_at_home() {
    let (mut t, mut l) = (Tiere::default(), Leben::neu(T0));
    adopt(&mut t, &mut l, "hund", "Bello");
    aktion::mitnehmen(&mut t, &l, "t1", T0).unwrap();
    let mut along = t.liste[0].clone();
    abrechnen(&mut along, T0 + 5 * STUNDE);
    assert_eq!(along.zuneigung, 60.0);
}

#[test]
fn a_stored_section_survives_a_round_trip_and_damage() {
    let (mut t, mut l) = (Tiere::default(), Leben::neu(T0));
    adopt(&mut t, &mut l, "katze", "Mia");
    adopt(&mut t, &mut l, "esel", "Grauchen");
    aktion::umbenennen(&mut t, "t1", "Minka", T0).unwrap();
    let again = lesen(&serde_json::to_value(&t).unwrap(), T0);
    assert_eq!(again, t);
    let broken = json!({
        "naechste": 4.0,
        "liste": [
            7, {"id": "t1", "art": "drache", "name": "Fuchur"},
            {"id": "t2", "art": "katze", "name": "Mia", "fell": 99.0, "ort": "dabei",
             "hunger": 1e9, "stand": T0 as f64 + 1e6},
            {"id": "t3", "art": "hund", "name": "Rex", "ort": "dabei"},
            {"id": "t2", "art": "hund", "name": "Doppelt"},
        ],
    });
    let out = lesen(&broken, T0);
    assert_eq!(out.liste.len(), 2);
    assert_eq!(out.naechste, 4);
    assert_eq!(out.liste[0].fell, 4);
    assert_eq!(out.liste[0].hunger, VOLL);
    assert_eq!(out.liste[0].stand, T0, "no time from the future");
    assert_eq!(out.liste[1].ort, Ort::Daheim, "only one pet along");
    assert_eq!(lesen(&serde_json::Value::Null, T0), Tiere::default());
}
