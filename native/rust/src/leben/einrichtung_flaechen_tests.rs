//! Tests of `einrichtung_flaechen.rs`.

use super::*;
use crate::leben::einrichtung::{self, Ergebnis, Wohnungen};
use crate::leben::wohnung_raum::typ_mit_masse;

const LOFT: &str = "innen/wohnen/loft";

fn flat() -> String {
    typ_mit_masse("altstadt/haus_a@10,20#2.1", 14.0, 11.0)
}

fn tun(w: &mut Wohnungen, typ: &str, a: Value) -> Result<Ergebnis, &'static str> {
    einrichtung::anwenden(w, "a", typ, &a, 5000)
}

fn legen(id: &str, ziel: &str) -> Value {
    json!({"art": "oberflaeche", "oberflaeche": id, "ziel": ziel})
}

fn zurueck_nehmen(ziel: &str) -> Value {
    json!({"art": "zuruecknehmen", "ziel": format!("oberflaeche:{ziel}")})
}

#[test]
fn a_room_costs_its_share_and_all_rooms_about_the_whole() {
    let mut w = Wohnungen::default();
    let n = bereiche(einrichtung::sicherstellen(&mut w, "a", &flat()))
        .raeume
        .len();
    assert!(n >= 3);
    let mut summe = 0;
    for r in 0..n {
        let res = tun(
            &mut w,
            &flat(),
            legen("boden_marmor", &format!("boden:r{r}")),
        )
        .unwrap();
        assert!(res.kosten > 0 && res.kosten < 180);
        assert_eq!(res.stand.boden, "boden_spilunke");
        summe += res.kosten;
    }
    assert!((180..180 + n as i64).contains(&summe), "{summe}");
    let nochmal = tun(&mut w, &flat(), legen("boden_marmor", "boden:r0")).unwrap();
    assert_eq!(nochmal.kosten, 0);
}

#[test]
fn the_whole_home_clears_single_areas_and_costs_only_what_changes() {
    let mut w = Wohnungen::default();
    let voll = tun(&mut w, &flat(), legen("decke_holz", "")).unwrap();
    assert_eq!((voll.kosten, voll.stand.decke.as_str()), (90, "decke_holz"));
    tun(&mut w, &flat(), legen("decke_nacht", "decke:r1")).unwrap();
    let r = tun(&mut w, &flat(), legen("decke_holz", "")).unwrap();
    assert!(r.kosten > 0 && r.kosten < 90, "only room 1 changes");
    assert!(r.stand.flaechen.is_empty());
}

#[test]
fn one_wall_or_every_wall_of_a_room() {
    let mut w = Wohnungen::default();
    let eine = tun(&mut w, &flat(), legen("wand_ziegel", "wand:r1:-x")).unwrap();
    assert_eq!(eine.stand.flaechen.len(), 1);
    let raum = tun(&mut w, &flat(), legen("wand_holz", "wand:r1")).unwrap();
    assert!(raum.stand.flaechen.len() >= 3);
    assert!(
        raum.stand
            .flaechen
            .keys()
            .all(|k| k.starts_with("wand:r1:"))
    );
    assert!(raum.kosten > eine.kosten);
    for falsch in ["wand:r1:oben", "wand:r99", "wand:w1:a", "boden:r1", "x"] {
        assert!(
            tun(&mut w, &flat(), legen("wand_holz", falsch)).is_err(),
            "{falsch}"
        );
    }
}

#[test]
fn taking_back_restores_the_single_areas() {
    let mut w = Wohnungen::default();
    let a = tun(&mut w, &flat(), legen("wand_ziegel", "wand:r1:-x")).unwrap();
    let b = tun(&mut w, &flat(), legen("wand_holz", "")).unwrap();
    assert!(b.stand.flaechen.is_empty());
    // The stack survives saving.
    let mut w = einrichtung::lesen(&serde_json::to_value(&w).unwrap());
    let r = tun(&mut w, &flat(), zurueck_nehmen("wand")).unwrap();
    assert_eq!(r.erstattung, b.kosten);
    assert_eq!(r.stand.wand, "wand_spilunke");
    assert_eq!(r.stand.flaechen, a.stand.flaechen);
    let r = tun(&mut w, &flat(), zurueck_nehmen("wand:r1:-x")).unwrap();
    assert_eq!(r.erstattung, a.kosten);
    assert!(r.stand.flaechen.is_empty());
}

#[test]
fn an_own_wall_takes_its_papers_along_and_brings_them_back() {
    let mut w = Wohnungen::default();
    let wand = json!({"art": "wand_bauen", "wand_art": "voll", "x0": 0.0, "z0": 3.0, "x1": 2.0, "z1": 3.0});
    let r = tun(&mut w, LOFT, wand).unwrap();
    let uid = r.stand.waende.last().unwrap().uid.clone();
    let key = format!("wand:{uid}:a");
    let mit = tun(&mut w, LOFT, legen("wand_ziegel", &key)).unwrap();
    assert_eq!(mit.stand.flaechen[&key], "wand_ziegel");
    let weg = tun(&mut w, LOFT, json!({"art": "wand_entfernen", "uid": uid})).unwrap();
    assert!(weg.stand.flaechen.is_empty());
    let da = tun(&mut w, LOFT, json!({"art": "zuruecknehmen", "ziel": uid})).unwrap();
    assert_eq!(da.stand.flaechen, mit.stand.flaechen);
}

#[test]
fn old_homes_read_unchanged_and_broken_areas_are_dropped() {
    let mut alt = json!(einrichtung::standard_stand(LOFT));
    alt.as_object_mut().unwrap().remove("decke");
    let st = &einrichtung::lesen(&json!({"eintraege": {"a": alt}})).eintraege["a"];
    assert_eq!(st.decke, DECKE);
    assert!(st.flaechen.is_empty());
    let roh = json!({
        "boden:r0": "boden_beton", "boden:r1": "wand_holz", "boden:r": "boden_beton",
        "wand:r0": "wand_holz", "wand:r0:-x": "wand_holz", "wand:w3:b": "wand_holz",
        "decke:r2:a": "decke_holz", "decke:r2": 5, "tuer:r1": "boden_beton",
    });
    let gelesen: Vec<_> = lesen(Some(&roh)).into_keys().collect();
    assert_eq!(gelesen, ["boden:r0", "wand:r0:-x", "wand:w3:b"]);
}

#[test]
fn a_template_brings_the_areas_along_in_the_same_home() {
    let mut w = Wohnungen::default();
    tun(&mut w, &flat(), legen("boden_beton", "boden:r1")).unwrap();
    let v = crate::leben::einrichtung_vorlage::aus(&w.eintraege["a"], "V", "").unwrap();
    let a = json!({"art": "vorlage_anwenden", "vorlage": v, "kaufen": true});
    let mut neu = Wohnungen::default();
    let gleich = tun(&mut neu, &flat(), a.clone());
    // The action takes the template by name; apply it directly instead.
    assert!(gleich.is_err());
    let spec = kat::raum(&flat());
    let mut lager = Vec::new();
    for (typ, erwartet) in [(flat(), 1), (LOFT.to_string(), 0)] {
        let mut st = einrichtung::standard_stand(&typ);
        st.moebel.clear();
        crate::leben::einrichtung_vorlage::anwenden(
            &mut st, spec, &v, 5000, &mut lager, true, false,
        )
        .unwrap();
        assert_eq!(st.flaechen.len(), erwartet, "{typ}");
    }
}
