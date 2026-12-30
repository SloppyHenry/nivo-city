use serde_json::json;

use super::super::wohnung_raum::{schluessel, typ_mit_masse};
use super::*;

const LOFT: &str = "innen/wohnen/loft";
const LAMPE: &str = "pendelleuchte_kugel";

fn leer(typ: &str, key: &str) -> Wohnungen {
    let mut w = Wohnungen::default();
    let st = e::sicherstellen(&mut w, key, typ);
    st.moebel.clear();
    st.waende.clear();
    w
}

fn setzen(w: &mut Wohnungen, teil: &str, x: f64, z: f64) -> Result<Stueck, &'static str> {
    let a = json!({"art": "setzen", "teil": teil, "x": x, "y": 1.0, "z": z});
    let r = e::anwenden(w, "a", LOFT, &a, 100_000)?;
    Ok(r.stand.moebel.last().expect("piece").clone())
}

#[test]
fn the_rules_hang_a_lamp_at_the_ceiling() {
    let mut w = leer(LOFT, "a");
    let m = setzen(&mut w, LAMPE, 0.0, 0.0).expect("hung");
    assert_eq!(m.y, 4.05, "not where the client says");
    assert!(m.wand.is_empty() && m.auf.is_empty());
}

#[test]
fn a_table_fits_under_a_lamp_and_nothing_hangs_into_another() {
    let mut w = leer(LOFT, "a");
    setzen(&mut w, "esstisch_rund", 0.0, 0.0).expect("table");
    setzen(&mut w, LAMPE, 0.0, 0.0).expect("lamp above the table");
    assert_eq!(
        setzen(&mut w, LAMPE, 0.1, 0.0).err(),
        Some("Dort hängt schon etwas")
    );
    setzen(&mut w, LAMPE, 2.0, 0.0).expect("beside it");
}

#[test]
fn a_lamp_never_hangs_too_low_or_into_high_furniture() {
    let def = kat::moebel_by_id(LAMPE).expect("lamp");
    let mut lang = def.clone();
    lang.hoehe = 2.4;
    let mut st = lesen_lampe(0.0);
    hoehe(&mut st, &lang, kat::raum(LOFT));
    assert_eq!(
        pruefen(&st, &lang, kat::raum(LOFT), &[], None),
        Err("Hängt zu tief für diesen Raum")
    );
    let mut w = leer(LOFT, "a");
    let hoch = kat::katalog()
        .iter()
        .filter(|d| d.montage == "boden")
        .max_by(|a, b| a.hoehe.total_cmp(&b.hoehe))
        .expect("high piece");
    setzen(&mut w, LAMPE, 0.0, 0.0).expect("lamp");
    let mut turm = hoch.clone();
    turm.hoehe = 3.5;
    let mut unten = lesen_lampe(BODEN_Y);
    unten.uid = "m99".into();
    let alle = &w.eintraege["a"].moebel;
    assert_eq!(
        pruefen(&unten, &turm, kat::raum(LOFT), alle, None),
        Err("Dort hängt etwas von der Decke")
    );
}

fn lesen_lampe(y: f64) -> Stueck {
    e::lesen_stueck(&json!({"uid": "m1", "teil": LAMPE, "x": 0.0, "y": y, "z": 0.0})).expect("lamp")
}

#[test]
fn stored_lamps_from_the_floor_go_up_to_the_ceiling() {
    let m = |uid: &str, teil: &str, x: f64| json!({"uid": uid, "teil": teil, "x": x, "y": 0.05, "z": 0.0});
    let raw = json!({"eintraege": {"a": {
        "typ": LOFT, "masse": 2, "rev": 4,
        "moebel": [m("m1", LAMPE, 0.0), m("m2", LAMPE, 0.5), m("m3", "esstisch_rund", 2.0)],
    }}});
    let w = e::lesen(&raw);
    let st = &w.eintraege["a"];
    assert_eq!(st.moebel.len(), 3, "nothing is lost");
    let oben = |uid: &str| st.moebel.iter().find(|m| m.uid == uid).expect("piece");
    assert_eq!((oben("m1").x, oben("m1").y), (0.0, 4.05));
    assert_eq!(oben("m2").y, 4.05);
    assert_eq!(oben("m3").y, BODEN_Y);
    let wieder = e::lesen(&json!(w));
    assert_eq!(wieder.eintraege["a"].rev, st.rev, "only once");
}

/// More lamps than the ceiling has room for: the rest goes into the storage although it is full.
#[test]
fn a_full_storage_takes_the_lamps_without_a_spot() {
    let breit = kat::katalog().iter().filter(|d| d.montage == DECKE);
    let lampe = &breit
        .max_by(|a, b| (a.breite * a.tiefe).total_cmp(&(b.breite * b.tiefe)))
        .expect("lamp")
        .id;
    let viele: Vec<_> = (0..80)
        .map(|i| json!({"uid": format!("m{i}"), "teil": lampe, "x": 0.0, "y": 0.05, "z": 0.0}))
        .collect();
    let voll = super::super::moebel_lager::MAX_ANZAHL;
    let raw = json!({
        "eintraege": {"a": {"typ": "innen/wohnen/wg_zimmer", "masse": 2, "rev": 1, "moebel": viele}},
        "lager": {"a": [{"teil": lampe, "farbe": "standard", "anzahl": voll}]},
    });
    let w = e::lesen(&raw);
    let raus = 80 - w.eintraege["a"].moebel.len() as i64;
    assert!(raus > 0, "not all lamps find a spot");
    assert_eq!(
        super::super::moebel_lager::bestand(&w.lager["a"], lampe),
        voll + raus
    );
    assert_eq!(e::lesen(&json!(w)), w);
}

#[test]
fn every_generated_flat_has_its_ceiling_and_open_stairs() {
    for (adr, etagen) in [
        ("altstadt/haus_a@10,20#2.1", 1),
        ("vorort/efh_a@4,4#0.2", 2),
    ] {
        let typ = typ_mit_masse(adr, 12.0, 11.0);
        let g = wohnung_raum::plan(&typ).expect("plan");
        assert_eq!(g.etagen, etagen);
        let spec = kat::raum(&typ);
        let erwartet = if g.etagen > 1 { 0.2 } else { 0.3 };
        assert!((spec.decke - (g.hoehe - erwartet)).abs() < 1e-6, "{typ}");
        assert!(!wohnung_raum::sperren(&typ).decke.is_empty());
        // Every spot not barred has a ceiling above it.
        let lampe = kat::moebel_by_id(LAMPE).expect("lamp");
        for (x, z) in umbau::ringe() {
            let mut m = lesen_lampe(spec.decke);
            (m.x, m.z) = (x, z);
            if e::pruefen(&m, lampe, spec, &[], None).is_err()
                || e::in_wand(&wohnung_raum::sperren(&typ), &m)
            {
                continue;
            }
            let (px, pz) = (x + g.breite * 0.5, z + g.tiefe * 0.5);
            let darueber = g.blocks.iter().any(|b| {
                (b.min[1] - (g.hoehe - erwartet + 0.2)).abs() < 1e-6
                    && (b.min[0]..=b.max[0]).contains(&px)
                    && (b.min[2]..=b.max[2]).contains(&pz)
            });
            assert!(darueber, "{typ}: no ceiling above {x} {z}");
        }
    }
}

#[test]
fn lamps_in_a_bought_flat_stay_out_of_its_walls() {
    let adr = "altstadt/haus_a@10,20#2.1";
    let typ = typ_mit_masse(adr, 12.0, 11.0);
    let key = schluessel("p1", adr);
    let mut w = leer(&typ, &key);
    let r = wohnung_raum::sperren(&typ).decke[0];
    let a = |x: f64, z: f64| json!({"art": "setzen", "teil": LAMPE, "x": x, "z": z});
    let mitte = a((r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5);
    assert!(e::anwenden(&mut w, &key, &typ, &mitte, 10_000).is_err());
    let spec = kat::raum(&typ);
    let frei = umbau::ringe()
        .find_map(|(x, z)| e::anwenden(&mut w, &key, &typ, &a(x, z), 10_000).ok())
        .expect("a free spot");
    assert_eq!(frei.stand.moebel[0].y, spec.decke);
}

#[test]
fn nothing_hangs_over_the_roof_terrace() {
    let typ = "innen/wohnen/penthouse";
    let mut w = leer(typ, "a");
    let mut haengen = |z: f64| {
        let a = json!({"art": "setzen", "teil": LAMPE, "x": 0.0, "z": z});
        e::anwenden(&mut w, "a", typ, &a, 100_000).err()
    };
    assert_eq!(haengen(7.5), Some("Dort ist keine Decke"));
    assert_eq!(haengen(4.5), None);
}
