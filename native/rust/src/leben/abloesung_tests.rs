use std::collections::BTreeMap;

use serde_json::json;

use super::*;
use crate::leben::eigentum::{Eigentum, SELBST};
use crate::leben::moebel_katalog as kat;
use crate::leben::umzug::{Akte, Gebaeude, umziehen};

const HAUS: &str = "hochhaeuser/schlank@10,20";
/// Three apartments per storey before, two now.
const HEUTE: [i64; 3] = [0, 2, 2];
const STUNDE: i64 = 3600;

fn besitzer(adressen: &[String]) -> Akte {
    let mut leben = Leben::neu(0);
    for a in adressen {
        leben.eigentum.push(Eigentum {
            adresse: a.clone(),
            preis: 7_000_000,
            seit: 5,
            stand: SELBST.into(),
            mieter: String::new(),
            miete: 40,
            abgerechnet: 0,
            bis: 0,
            runde: 1,
            wert: String::new(),
        });
    }
    Akte {
        leben,
        ort: String::new(),
    }
}

fn schlank() -> Vec<Gebaeude> {
    vec![Gebaeude {
        id: HAUS.into(),
        x: 10.0,
        z: 20.0,
        zaehlung: HEUTE.to_vec(),
    }]
}

/// Anna's furnished third apartment; Ben owns `belegt` others.
fn alter_stand(belegt: &[&str]) -> (BTreeMap<String, Akte>, Wohnungen, String) {
    let alt = format!("{HAUS}#2.3");
    let ben: Vec<String> = belegt.iter().map(|n| format!("{HAUS}#{n}")).collect();
    let s = BTreeMap::from([
        ("anna".to_string(), besitzer(std::slice::from_ref(&alt))),
        ("ben".to_string(), besitzer(&ben)),
    ]);
    let mut w = Wohnungen::default();
    let typ = wohnung_raum::typ_mit_masse(&alt, 2.5, 3.2);
    let key = wohnung_raum::schluessel("anna", &alt);
    let mut stand = e::standard_stand(&typ);
    stand.moebel = e::standard_stand("innen/wohnen/einzimmer").moebel;
    assert!(!stand.moebel.is_empty());
    w.eintraege.insert(key.clone(), stand);
    let r = kat::raum(&typ);
    let wand = json!({"art": "wand_bauen", "x0": -r.breite * 0.5, "z0": 0.5, "x1": 0.0, "z1": 0.5,
        "wand_art": "trockenbau", "tuer": false});
    e::anwenden(&mut w, &key, &typ, &wand, 1_000_000).expect("an own wall");
    (s, w, alt)
}

#[test]
fn the_third_flat_moves_to_a_free_one_once_with_all_furniture() {
    let (mut s, mut w, alt) = alter_stand(&["2.1"]);
    let moebel = w.eintraege[&format!("anna|{alt}")].moebel.clone();
    let vorher = s["anna"].leben.eigentum[0].clone();
    let b = umziehen(&mut s, &mut w, &[], &schlank(), STUNDE);
    let neu = &s["anna"].leben.eigentum[0];
    assert_eq!(neu.adresse, format!("{HAUS}#2.2"));
    assert_eq!((neu.preis, neu.miete, &neu.wert), (vorher.preis, 40, &alt));
    assert_eq!(b.folgen["anna"].gekauft, 1);
    assert_eq!(
        (b.folgen["anna"].abgeloest, b.folgen["anna"].erstattung),
        (0, 0)
    );
    assert_eq!(w.eintraege[&format!("anna|{HAUS}#2.2")].moebel, moebel);
    let stand = (s.clone(), w.clone());
    let b = umziehen(&mut s, &mut w, &[], &schlank(), 2 * STUNDE);
    assert!(b.folgen.is_empty(), "second load");
    assert_eq!((s, w), stand);
}

#[test]
fn without_a_free_flat_price_and_furniture_come_back_once() {
    let (mut s, mut w, alt) = alter_stand(&["1.1", "1.2", "2.1", "2.2"]);
    let key = format!("anna|{alt}");
    let stand = w.eintraege[&key].clone();
    let extra =
        stand.waende.iter().map(e::wand_preis).sum::<i64>() + einrichtung_flaechen::bezahlt(&stand);
    let b = umziehen(&mut s, &mut w, &[], &schlank(), STUNDE);
    let f = &b.folgen["anna"];
    assert!(s["anna"].leben.eigentum.is_empty());
    assert_eq!((f.abgeloest, f.gekauft), (1, 0));
    assert_eq!(f.erstattung, 7_000_000 + extra);
    assert!(!w.eintraege.contains_key(&key));
    let im_lager: i64 = w.lager["anna"].iter().map(|p| p.anzahl).sum();
    assert_eq!(im_lager as usize, stand.moebel.len());
    assert_eq!(f.eingelagert, stand.moebel.len());
    assert!(!b.folgen.contains_key("ben"));
    let nachher = (s.clone(), w.clone());
    let b = umziehen(&mut s, &mut w, &[], &schlank(), 2 * STUNDE);
    assert!(b.folgen.is_empty(), "second load pays nothing");
    assert_eq!((s, w), nachher);
}

#[test]
fn a_full_storage_takes_all_the_furniture_and_open_rent_is_paid() {
    let (mut s, mut w, alt) = alter_stand(&["1.1", "1.2", "2.1", "2.2"]);
    s.get_mut("anna").unwrap().leben.eigentum[0].stand = VERMIETET.into();
    let stand = w.eintraege[&format!("anna|{alt}")].clone();
    let l = w.lager.entry("anna".into()).or_default();
    for i in 0..lager::MAX_POSTEN {
        assert!(lager::legen(
            l,
            "stuhl_billig",
            &format!("#{i:06x}"),
            lager::MAX_ANZAHL
        ));
    }
    let vorher: i64 = l.iter().map(|p| p.anzahl).sum();
    let b = umziehen(&mut s, &mut w, &[], &schlank(), 10 * STUNDE + 5);
    let f = &b.folgen["anna"];
    assert_eq!(f.eingelagert, stand.moebel.len());
    let extra =
        stand.waende.iter().map(e::wand_preis).sum::<i64>() + einrichtung_flaechen::bezahlt(&stand);
    let geld = 7_000_000 + 10 * 40 + extra;
    assert_eq!(f.erstattung, geld, "no money instead of furniture");
    // The save keeps what lies beyond the limits, and loading again changes nothing.
    let mut w = e::lesen(&json!(w));
    let l = &w.lager["anna"];
    let nachher: i64 = l.iter().map(|p| p.anzahl).sum();
    assert_eq!(nachher - vorher, stand.moebel.len() as i64);
    for m in &stand.moebel {
        assert!(
            l.iter().any(|p| p.teil == m.teil && p.farbe == m.farbe),
            "{}",
            m.teil
        );
    }
    let fest = w.clone();
    let b = umziehen(&mut s, &mut w, &[], &schlank(), 20 * STUNDE);
    assert!(b.folgen.is_empty());
    assert_eq!(w, fest);
    // Taking out works, putting in only below the limits.
    let l = w.lager.get_mut("anna").unwrap();
    let teil = stand.moebel[0].teil.clone();
    let farbe = stand.moebel[0].farbe.clone();
    assert!(lager::nehmen_genau(l, &teil, &farbe, 1));
    assert!(!lager::legen(l, "stuhl_billig", "#000000", 1));
}

/// Shops and agencies belong to nobody: what a player can own is a home, a flat, a vehicle and
/// what they carry, so a shop room that becomes an agency takes nothing away.
#[test]
fn no_player_owns_or_rents_a_shop() {
    let leben = json!(besitzer(&[format!("{HAUS}#1.1")]).leben);
    for (feld, _) in leben.as_object().unwrap() {
        assert!(
            !feld.contains("laden") && !feld.contains("geschaeft"),
            "{feld}"
        );
    }
    // The ground floor has no door of its own: nothing there can be bought.
    let a = wohnung::adresse(&format!("{HAUS}#0.1"));
    assert!(a.is_none_or(|a| a.ganz()), "a shop room is no flat");
}
