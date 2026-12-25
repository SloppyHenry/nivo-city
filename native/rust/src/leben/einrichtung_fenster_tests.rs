use serde_json::json;

use super::super::einpassen::beim_betreten;
use super::super::einrichtung::{Wohnungen, anwenden};
use super::super::wohnung_raum::{schluessel, typ_mit_masse};
use super::*;

const ADR: &str = "stadtbauten/altbau_eck@10,20#1.1";

fn typ() -> String {
    typ_mit_masse(ADR, 9.0, 9.0)
}

/// A furnishing with `n` pictures in front of the first window.
fn verhaengt(teil: &str, n: usize) -> (Wohnungen, String, Loch) {
    let typ = typ();
    let loch = wohnung_raum::fenster(&typ)[0];
    let mitte = (loch.lage[0] + loch.lage[1]) * 0.5;
    let def = kat::moebel_by_id(teil).expect("piece");
    let (x, z) = ort::an_der_wand(def, kat::raum(&typ), loch.wand, mitte, mitte);
    let rot = WAENDE.iter().find(|w| w.0 == loch.wand).expect("wall").1;
    let y = loch.hoehe[0] + 0.1;
    let moebel: Vec<_> = (0..n)
        .map(|i| json!({"uid": format!("m{i}"), "teil": teil, "x": x, "y": y, "z": z, "rot": rot, "wand": loch.wand}))
        .collect();
    let key = schluessel("p1", ADR);
    let raw = json!({"eintraege": {(key.clone()): {"typ": typ, "masse": 9, "rev": 1,
        "naechste_id": 99, "wand": "wand_spilunke", "boden": "boden_spilunke",
        "moebel": moebel}}});
    (super::super::einrichtung::lesen(&raw), key, loch)
}

#[test]
fn a_picture_in_front_of_a_window_moves_aside() {
    let (mut w, key, _) = verhaengt("bild_poster_neon", 1);
    let alt = w.eintraege[&key].moebel[0].clone();
    assert_eq!(beim_betreten(&mut w, &key, &typ()), Some((0, 0)));
    let neu = w.eintraege[&key].moebel[0].clone();
    assert!((alt.x, alt.z) != (neu.x, neu.z));
    assert_eq!((alt.uid, alt.y), (neu.uid.clone(), neu.y));
    assert!(!verdeckt(&wohnung_raum::fenster(&typ()), &neu));
    assert_eq!(beim_betreten(&mut w, &key, &typ()), None, "only once");
}

/// More wide pieces than the walls take: the rest goes into the storage although it is full.
#[test]
fn nothing_gets_lost() {
    let n = 60;
    let wand = kat::katalog().iter().filter(|d| d.montage == "wand");
    let breit = &wand
        .filter(|d| !d.id.starts_with("vorhang") && d.hoehe < 1.5)
        .max_by(|a, b| a.breite.total_cmp(&b.breite))
        .expect("piece")
        .id;
    let (mut w, key, _) = verhaengt(breit, n);
    let voll = lager::MAX_ANZAHL;
    let mut l = Lager::new();
    assert!(lager::legen(&mut l, breit, "standard", voll));
    w.lager.insert("p1".into(), l);
    let da = w.eintraege[&key].moebel.len();
    let (raus, geld) = beim_betreten(&mut w, &key, &typ()).expect("moved");
    let haengt = w.eintraege[&key].moebel.len();
    assert_eq!(haengt + raus, da);
    assert!(raus > 0, "{breit}: not all find a wall");
    let liegt = lager::bestand(&w.lager["p1"], breit);
    assert_eq!((liegt, geld), (voll + raus as i64, 0));
    let noch = super::super::einrichtung::lesen(&json!(w));
    assert_eq!(noch.lager, w.lager, "still there when read again");
}

#[test]
fn curtains_may_hang_there_and_new_pictures_not() {
    let (mut w, key, loch) = verhaengt("vorhang_einfach", 1);
    assert_eq!(beim_betreten(&mut w, &key, &typ()), None);
    let (v, _, _) = verhaengt("bild_poster_neon", 1);
    let m = &v.eintraege[&key].moebel[0];
    w.eintraege.get_mut(&key).expect("home").moebel.clear();
    let mut a = json!({"art": "setzen", "teil": m.teil, "x": m.x, "y": m.y, "z": m.z,
        "rot": m.rot, "wand": loch.wand});
    let res = anwenden(&mut w, &key, &typ(), &a, 10_000);
    assert_eq!(res.err(), Some("Dort ist ein Fenster"));
    a["teil"] = json!("vorhang_einfach");
    let res = anwenden(&mut w, &key, &typ(), &a, 10_000);
    assert!(res.is_ok(), "{:?}", res.err());
}
