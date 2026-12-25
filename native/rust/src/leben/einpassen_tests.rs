use super::*;
use crate::leben::einrichtung::{pruefen, standard_stand};
use serde_json::Value;

const ALT: &str = "hochhaeuser/mt_wohn@10,20#2.1";
const NEU: &str = "hochhaeuser/mt_wohn@12,20#2.1";

fn heime(typ: &str, schluessel: &str) -> Wohnungen {
    let mut w = Wohnungen::default();
    w.eintraege
        .insert(schluessel.to_string(), standard_stand(typ));
    w
}

fn setzen(w: &mut Wohnungen, key: &str, typ: &str, teil: &str, felder: Value) -> bool {
    let mut a = json!({"art": "setzen", "teil": teil});
    for (k, v) in felder.as_object().unwrap() {
        a[k] = v.clone();
    }
    e::anwenden(w, key, typ, &a, 1_000_000).is_ok()
}

fn gueltig(s: &WohnungStand) {
    let (spec, sperren) = (kat::raum(&s.typ), wohnung_raum::sperren(&s.typ));
    for m in &s.moebel {
        let def = kat::moebel_by_id(&m.teil).unwrap();
        pruefen(m, def, spec, &s.moebel, Some(&m.uid))
            .unwrap_or_else(|f| panic!("{} in {}: {f}", m.teil, s.typ));
        assert!(!e::in_wand(&sperren, m), "{} in a wall", m.teil);
    }
}

fn im_lager(w: &Wohnungen, spieler: &str) -> usize {
    let l = w.lager.get(spieler).into_iter().flatten();
    l.map(|p| p.anzahl as usize).sum()
}

#[test]
fn every_home_fits_into_every_other_kind_without_losing_a_piece() {
    let typen: Vec<&str> = kat::RAEUME.iter().map(|r| r.typ).collect();
    for von in &typen {
        for nach in typen.iter().filter(|n| *n != von) {
            let mut w = heime(von, "p1");
            let n = w.eintraege["p1"].moebel.len();
            neues_modell(&mut w, "p1", nach);
            let s = &w.eintraege["p1"];
            assert_eq!(&s.typ, nach);
            assert_eq!(s.moebel.len() + im_lager(&w, "p1"), n, "{von} -> {nach}");
            gueltig(s);
        }
    }
}

#[test]
fn the_same_or_an_unknown_model_changes_nothing() {
    let mut w = heime("innen/wohnen/loft", "p1");
    let vorher = w.clone();
    for typ in ["innen/wohnen/loft", "", "gibtsnicht"] {
        assert_eq!(neues_modell(&mut w, "p1", typ), 0);
    }
    assert_eq!(w, vorher);
}

#[test]
fn a_bought_flat_is_rearranged_once_when_its_owner_walks_in() {
    let key = wohnung_raum::schluessel("p1", ALT);
    let alt = wohnung_raum::typ_mit_masse(ALT, 14.0, 12.0);
    let mut w = heime(&alt, &key);
    let r = kat::raum(&alt);
    let mut n = 0;
    for i in -8..=8 {
        for k in -8..=8 {
            let (x, z) = (
                f64::from(i) * r.breite / 17.0,
                f64::from(k) * r.tiefe / 17.0,
            );
            n += usize::from(setzen(
                &mut w,
                &key,
                &alt,
                "stuhl_holz",
                json!({"x": x, "z": z}),
            ));
        }
    }
    let wand = json!({"ort": "auto", "x": r.breite * 0.5, "z": 1.0});
    n += usize::from(setzen(&mut w, &key, &alt, "bild_poster_schrott", wand));
    assert!(n > 20, "{n} pieces");
    let mut w2 = w.clone();
    // Another address, and a smaller unit under the same address.
    for (neu, w) in [
        (wohnung_raum::typ_mit_masse(NEU, 12.0, 11.0), &mut w),
        (wohnung_raum::typ_mit_masse(ALT, 9.0, 9.0), &mut w2),
    ] {
        // The phone knows no size: nothing moves yet.
        assert!(beim_betreten(w, &key, &wohnung_raum::typ_von(NEU)).is_none());
        let (weg, geld) = beim_betreten(w, &key, &neu).expect("another plan");
        let s = &w.eintraege[&key];
        assert_eq!((s.moebel.len() + weg, geld), (n, 0));
        assert_eq!(im_lager(w, "p1"), weg);
        gueltig(s);
        let fertig = w.clone();
        assert!(beim_betreten(w, &key, &neu).is_none(), "only once");
        assert_eq!(*w, fertig);
    }
}

#[test]
fn riders_stay_on_their_carrier() {
    let (von, nach) = ("innen/wohnen/loft", "innen/wohnen/wg_zimmer");
    let mut w = heime(von, "p1");
    // A carrier on the first free spot.
    let traeger = kat::katalog()
        .iter()
        .find(|d| d.ablage > 0.3 && d.montage == "boden" && d.breite < 1.5)
        .expect("a piece with a top");
    let steht = (-6..=6).any(|i| {
        (-6..=6).any(|k| {
            let ort = json!({"x": f64::from(i) * 0.5, "z": f64::from(k) * 0.5});
            setzen(&mut w, "p1", von, &traeger.id, ort)
        })
    });
    assert!(steht);
    let tisch = w.eintraege["p1"].moebel.last().unwrap().clone();
    let klein = kat::katalog()
        .iter()
        .filter(|d| d.aufstellbar && d.montage != "wand")
        .find(|d| {
            let a = json!({"x": tisch.x, "z": tisch.z, "auf": tisch.uid});
            setzen(&mut w, "p1", von, &d.id, a)
        });
    assert!(klein.is_some(), "a small piece fits on it");
    neues_modell(&mut w, "p1", nach);
    let s = &w.eintraege["p1"];
    gueltig(s);
    if let Some(r) = s.moebel.iter().find(|m| !m.auf.is_empty()) {
        let t = s.moebel.iter().find(|m| m.uid == r.auf).expect("carrier");
        assert!((r.x - t.x).abs() < 0.02 && (r.z - t.z).abs() < 0.02);
    } else {
        assert!(im_lager(&w, "p1") >= 2, "both in storage");
    }
}

#[test]
fn a_full_storage_takes_the_pieces_too() {
    let mut w = heime("innen/wohnen/penthouse", "p1");
    let s = w.eintraege.get_mut("p1").unwrap();
    // Twenty beds do not fit into the small room.
    let bett = s
        .moebel
        .iter()
        .find(|m| m.teil == "bett_schrott")
        .cloned()
        .unwrap();
    s.moebel = (0..20)
        .map(|i| Stueck {
            uid: format!("m{}", 100 + i),
            ..bett.clone()
        })
        .collect();
    s.waende.clear();
    let mut l = Lager::new();
    assert!(lager::legen(
        &mut l,
        "bett_schrott",
        &bett.farbe,
        lager::MAX_ANZAHL
    ));
    w.lager.insert("p1".into(), l);
    let geld = neues_modell(&mut w, "p1", "innen/wohnen/wg_zimmer");
    let raus = 20 - w.eintraege["p1"].moebel.len() as i64;
    assert!(raus > 0);
    assert_eq!(geld, 0, "no money instead of furniture");
    assert_eq!(im_lager(&w, "p1") as i64, lager::MAX_ANZAHL + raus);
    assert_eq!(
        e::lesen(&json!(w)).lager,
        w.lager,
        "still there when read again"
    );
}

/// Sizes of flats before and after their towers got new floor plans (wall of the door, depth).
const UMGEBAUT: [(&str, [f64; 2], [f64; 2]); 8] = [
    ("hochhaeuser/mt_wohn@10,20#1.4", [3.25, 1.5], [5.0, 3.75]),
    ("hochhaeuser/mt_wohn@10,20#3.2", [2.75, 4.25], [3.25, 2.5]),
    ("hochhaeuser/mt_kasten@10,20#3.2", [3.75, 4.5], [3.5, 3.75]),
    ("hochhaeuser/mt_schmal@10,20#5.3", [4.5, 2.75], [3.25, 3.25]),
    ("hochhaeuser/podium@10,20#3.1", [2.75, 2.75], [4.0, 2.0]),
    ("hochhaeuser/schlank@10,20#3.2", [2.25, 2.0], [5.75, 1.75]),
    (
        "stadtbauten/altbau_eck@10,20#3.3",
        [2.75, 2.75],
        [1.25, 0.5],
    ),
    (
        "stadtbauten/gruenderzeit@10,20#1.1",
        [3.0, 4.5],
        [2.75, 3.5],
    ),
];
/// `InteriorFlats.DEPTH_EXTRA` of the game.
const TIEFER: f64 = 1.2;

#[test]
fn furniture_of_a_flat_in_a_rebuilt_tower_is_all_there() {
    for (adresse, alt, neu) in UMGEBAUT {
        let key = wohnung_raum::schluessel("p1", adresse);
        let typ = |m: [f64; 2]| wohnung_raum::typ_mit_masse(adresse, m[0], m[1] + TIEFER);
        let mut w = heime(&typ(alt), &key);
        let r = kat::raum(&typ(alt));
        for (i, teil) in ["bett_schrott", "sofa_solide", "stuhl_holz"]
            .iter()
            .cycle()
            .take(60)
            .enumerate()
        {
            let x = ((i % 10) as f64 / 9.0 - 0.5) * (r.breite - 1.0);
            let z = ((i / 10) as f64 / 5.0 - 0.5) * (r.tiefe - 1.0);
            setzen(&mut w, &key, &typ(alt), teil, json!({"x": x, "z": z}));
        }
        let mut vorher: Vec<_> = w.eintraege[&key]
            .moebel
            .iter()
            .map(|m| m.teil.clone())
            .collect();
        assert!(vorher.len() > 5, "{adresse}: {} pieces", vorher.len());
        let geld = beim_betreten(&mut w, &key, &typ(neu)).map_or(0, |(_, geld)| geld);
        assert_eq!(geld, 0, "{adresse}: nothing is sold");
        gueltig(&w.eintraege[&key]);
        let mut nachher: Vec<_> = w.eintraege[&key]
            .moebel
            .iter()
            .map(|m| m.teil.clone())
            .collect();
        for p in w.lager.get("p1").into_iter().flatten() {
            nachher.extend((0..p.anzahl).map(|_| p.teil.clone()));
        }
        vorher.sort();
        nachher.sort();
        assert_eq!(vorher, nachher, "{adresse}");
    }
}
