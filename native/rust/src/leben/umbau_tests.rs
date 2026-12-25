use super::*;
use crate::leben::einrichtung::{lesen, pruefen};
use serde_json::{Value, json};

const HEIME: [(&str, f64, f64, f64); 4] = [
    ("innen/wohnen/einzimmer", 5.0, 7.0, 1.0),
    ("innen/wohnen/wg_zimmer", 4.0, 4.0, -1.0),
    ("innen/wohnen/loft", 8.0, 10.0, -1.0),
    ("innen/wohnen/penthouse", 10.0, 15.0, -1.0),
];

fn stueck(uid: &str, teil: &str, x: f64, z: f64, rot: i64, wand: &str) -> Value {
    let y = if wand.is_empty() { 0.05 } else { 1.4 };
    json!({"uid": uid, "teil": teil, "x": x, "y": y, "z": z, "rot": rot, "wand": wand})
}

/// The starter furnishing as it was stored before: no `masse`.
fn alter_stand(typ: &str, b: f64, t: f64, s: f64) -> Value {
    let (rx, rz) = (b * 0.5, t * 0.5);
    let (rot, wand) = if s > 0.0 { (1, "+x") } else { (3, "-x") };
    let (rot_o, wand_o) = if s > 0.0 { (3, "-x") } else { (1, "+x") };
    let (bx, bz) = (s * (rx - 1.5), rz - 1.9);
    json!({"typ": typ, "rev": 7, "naechste_id": 20, "moebel": [
        stueck("m1", "toilette_schrott", s * (rx - 0.35), rz - 0.31, 2, ""),
        stueck("m2", "spiegel_schrott", s * (rx - 0.03), rz - 1.2, rot, wand),
        stueck("m3", "bett_schrott", s * (rx - 0.6), -rz + 1.05, 2, ""),
        stueck("m4", "herd_schrott", -s * (rx - 0.33), 0.0, rot_o, ""),
        stueck("m5", "spuele_schrott", -s * (rx - 0.33), 0.66, rot_o, ""),
        stueck("m6", "tisch_schrott", -s * (rx - 1.6), rz - 0.6, 0, ""),
        stueck("m7", "stuhl_schrott", -s * (rx - 1.6), rz - 1.4, 0, ""),
        stueck("m8", "bild_poster_schrott", -s * (rx - 0.03), -1.2, rot_o, wand_o),
    ], "waende": [
        {"uid": "w9", "x0": bx, "z0": bz, "x1": bx, "z1": rz, "art": "voll"},
        {"uid": "w10", "x0": bx, "z0": bz, "x1": s * rx, "z1": bz, "art": "tuer", "tuer": "tuer_schrott"},
    ], "abriss": [{"uid": "a11", "x0": -0.2, "z0": rz - 1.0, "x1": 0.4, "z1": rz - 0.4}]})
}

#[test]
fn old_homes_keep_everything_at_its_wall() {
    for (typ, b, t, s) in HEIME {
        let raw = json!({"eintraege": {"p1": alter_stand(typ, b, t, s)}});
        let w = lesen(&raw);
        let st = &w.eintraege["p1"];
        let r = kat::raum(typ);
        let (rx, rz) = (r.breite * 0.5, r.tiefe * 0.5);
        assert_eq!((st.masse, st.rev, st.moebel.len()), (STAND_MASSE, 8, 8));
        for m in &st.moebel {
            let def = kat::moebel_by_id(&m.teil).unwrap();
            pruefen(m, def, r, &st.moebel, Some(&m.uid))
                .unwrap_or_else(|e| panic!("{typ} {}: {e}", m.teil));
        }
        let m = |i: usize| (st.moebel[i].x, st.moebel[i].z);
        let nah = |a: f64, b: f64| (a - b).abs() < 0.011;
        assert!(
            nah(m(0).0, s * (rx - 0.35)) && nah(m(0).1, rz - 0.31),
            "{typ} toilet"
        );
        assert!(nah(m(1).0, s * (rx - 0.03)), "{typ} mirror on its wall");
        assert!(
            nah(m(2).0, s * (rx - 0.6)) && nah(m(2).1, -rz + 1.05),
            "{typ} bed"
        );
        assert!(nah(m(4).1 - m(3).1, 0.66), "{typ} kitchen stays together");
        assert!(nah(m(6).1 - m(5).1, -0.8), "{typ} chair at the table");
        assert!(
            nah(st.waende[0].z1, rz) && nah(st.waende[1].x1, s * rx),
            "{typ} walls"
        );
        assert!(nah(st.waende[0].x0, st.waende[0].x1), "{typ} straight");
        assert!(nah(st.waende[0].x0, st.waende[1].x0), "{typ} corner closed");
        assert_eq!(st.abriss.len(), 1);
    }
}

#[test]
fn converting_happens_once() {
    let raw = json!({"eintraege": {"p1": alter_stand("innen/wohnen/loft", 8.0, 10.0, -1.0)}});
    let once = lesen(&raw);
    let again = lesen(&json!(once));
    assert_eq!(once, again);
}

#[test]
fn small_pieces_stay_on_their_carrier() {
    let mut raw = alter_stand("innen/wohnen/einzimmer", 5.0, 7.0, 1.0);
    let mut klein = stueck("m12", "stuhl_schrott", -0.8, 2.8, 0, "");
    klein["auf"] = json!("m6");
    raw["moebel"].as_array_mut().unwrap().push(klein);
    let w = lesen(&json!({"eintraege": {"p1": raw}}));
    let st = &w.eintraege["p1"].moebel;
    let von = |uid: &str| st.iter().find(|m| m.uid == uid).unwrap();
    let (t, k) = (von("m6"), von("m12"));
    assert!((k.x - t.x - (-0.8 + 0.9)).abs() < 0.02, "{} {}", k.x, t.x);
    assert!((k.z - t.z - (2.8 - 2.9)).abs() < 0.02);
}

/// Old free spots of a flat, each with a chair.
fn stuehle(typ: &str) -> Vec<Value> {
    let alt = super::super::wohnung_raum::plan_alt(typ).unwrap();
    let mut out = Vec::new();
    for r in &alt.raeume {
        for (dx, dz) in [(0.5, 0.5), (-0.5, -0.5)] {
            let x = if dx > 0.0 { r.rect[0] } else { r.rect[2] } + dx - alt.breite * 0.5;
            let z = if dz > 0.0 { r.rect[1] } else { r.rect[3] } + dz - alt.tiefe * 0.5;
            out.push(stueck(
                &format!("m{}", out.len() + 1),
                "stuhl_holz",
                x,
                z,
                0,
                "",
            ));
        }
    }
    out
}

#[test]
fn bought_flats_stay_valid_and_lose_nothing() {
    for gruppe in [
        "slums",
        "hochhaeuser",
        "altstadt",
        "haeuser",
        "wolkenkratzer",
    ] {
        for nr in 1..12 {
            for masse in ["", "~12.0x11.0", "~4.3x5.7"] {
                let adr = format!("{gruppe}/h@3,4#5.{nr}");
                let typ = format!("wohnung:{adr}{masse}");
                let moebel = stuehle(&typ);
                let n = moebel.len();
                let key = format!("p1|{adr}");
                let w = lesen(&json!({"eintraege": {&key: {"typ": typ, "moebel": moebel}}}));
                let st = &w.eintraege[&key];
                let lager: i64 = w
                    .lager
                    .get("p1")
                    .map_or(0, |l| lager::bestand(l, "stuhl_holz"));
                assert_eq!(st.moebel.len() + lager as usize, n, "{typ}");
                assert!(lager <= 1, "{typ}: {lager} of {n} in the storage");
                let sperren = super::super::wohnung_raum::sperren(&typ);
                let spec = kat::raum(&typ);
                for m in &st.moebel {
                    assert!(!e::in_wand(&sperren, m), "{typ} {} in a wall", m.uid);
                    assert!(m.x.abs() < spec.breite * 0.5 && m.z.abs() < spec.tiefe * 0.5);
                }
            }
        }
    }
}

/// A piece without a spot in the grown rooms goes into the storage although it is full.
#[test]
fn a_full_storage_takes_what_finds_no_spot() {
    let mut raus = 0;
    for nr in 1..12 {
        let adr = format!("slums/h@3,4#5.{nr}");
        let typ = format!("wohnung:{adr}~4.3x5.7");
        // Sofas all over the old flat: those that land in a wall find no free spot.
        let alt = super::super::wohnung_raum::plan_alt(&typ).unwrap();
        let moebel: Vec<Value> = (0..70)
            .map(|i| {
                let x = alt.breite * ((i % 10) as f64 / 10.0 - 0.45);
                let z = alt.tiefe * ((i / 10) as f64 / 7.0 - 0.43);
                stueck(&format!("m{}", i + 1), "sofa_solide", x, z, 0, "")
            })
            .collect();
        let key = format!("p1|{adr}");
        let voll =
            json!([{"teil": "sofa_solide", "farbe": "standard", "anzahl": lager::MAX_ANZAHL}]);
        let w = lesen(&json!({
            "eintraege": {&key: {"typ": typ, "moebel": moebel}}, "lager": {"p1": voll},
        }));
        let da = lager::bestand(&w.lager["p1"], "sofa_solide") - lager::MAX_ANZAHL;
        assert_eq!(w.eintraege[&key].moebel.len() as i64 + da, 70, "{typ}");
        assert_eq!(lesen(&json!(w)), w);
        raus += da;
    }
    assert!(raus > 0, "some did not find a spot");
}

#[test]
fn templates_grow_with_the_home() {
    let alt = alter_stand("innen/wohnen/loft", 8.0, 10.0, -1.0);
    let raw = json!({
        "eintraege": {"p1": alt},
        "vorlagen": {"p1": [{"name": "Alt", "moebel": alt["moebel"], "waende": alt["waende"]}]},
    });
    let w = lesen(&raw);
    let v = &w.vorlagen["p1"][0];
    assert_eq!(v.masse, STAND_MASSE);
    let lage = |l: &[Stueck]| l.iter().map(|m| (m.x, m.z)).collect::<Vec<_>>();
    assert_eq!(lage(&v.moebel), lage(&w.eintraege["p1"].moebel));
}
