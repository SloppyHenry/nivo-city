use std::collections::BTreeSet;

use serde_json::{Value, json};

use super::einrichtung::{Wohnungen, anwenden, lesen};
use super::einrichtung_motiv::{katalog, motive};
use super::moebel_katalog as kat;

const TYP: &str = "innen/wohnen/einzimmer";

fn tun(w: &mut Wohnungen, a: Value) -> Result<Vec<(String, String)>, &'static str> {
    anwenden(w, "a", TYP, &a, 9999).map(|r| {
        r.stand
            .moebel
            .into_iter()
            .filter(|m| !m.motiv.is_empty())
            .map(|m| (m.uid, m.motiv))
            .collect()
    })
}

fn rahmen_setzen(teil: &str, z: f64) -> Value {
    json!({"art": "setzen", "teil": teil, "x": -3.41, "y": 1.4, "z": z, "rot": 1, "wand": "-x"})
}

#[test]
fn every_frame_has_a_motif_of_its_format() {
    let k = katalog();
    let ids: BTreeSet<&str> = motive().iter().map(|m| m.id.as_str()).collect();
    assert_eq!(ids.len(), 48, "ids are unique");
    for (teil, r) in k["rahmen"].as_object().expect("frames") {
        assert!(kat::moebel_by_id(teil).is_some(), "{teil}");
        assert!(
            motive()
                .iter()
                .any(|m| r["motiv"] == m.id && r["format"] == m.format),
            "{teil}"
        );
    }
}

#[test]
fn motif_is_checked_kept_and_stored() {
    let mut w = Wohnungen::default();
    let vorher = tun(&mut w, rahmen_setzen("wandbild_solide", 2.5)).expect("placed");
    let uid = vorher.last().expect("frame").0.clone();
    assert_eq!(vorher.last().expect("frame").1, "abendstadt");
    tun(&mut w, json!({"art": "motiv", "uid": uid, "motiv": "koi"})).expect("fits");
    for (id, grund) in [("eule", "portrait"), ("sturm", "large"), ("nix", "unknown")] {
        assert!(
            tun(&mut w, json!({"art": "motiv", "uid": uid, "motiv": id})).is_err(),
            "{grund}"
        );
    }
    tun(
        &mut w,
        json!({"art": "bewegen", "uid": uid, "x": -3.41, "y": 1.5, "z": 2.3, "rot": 1, "wand": "-x"}),
    )
    .expect("moved");
    let back = lesen(&json!(w));
    let st = &back.eintraege["a"].moebel;
    assert_eq!(
        st.iter().find(|m| m.uid == uid).expect("still there").motiv,
        "koi",
        "moving and saving keep the picture"
    );
    let stuhl = st.iter().find(|m| m.motiv.is_empty()).expect("no frame");
    let a = json!({"art": "motiv", "uid": stuhl.uid, "motiv": "koi"});
    assert!(tun(&mut w, a).is_err(), "a chair shows no picture");
}

#[test]
fn old_homes_get_fixed_different_motifs() {
    let bild = |n: u32, z: f64| json!({"uid": format!("m{n}"), "teil": "wandbild_billig", "x": -3.41, "y": 1.4, "z": z, "rot": 1, "wand": "-x"});
    let mut kaputt = bild(3, 2.0);
    kaputt["motiv"] = json!("gone");
    let raw = json!({"eintraege": {"a": {"typ": TYP, "masse": 9, "rev": 1, "naechste_id": 4,
        "wand": "wand_spilunke", "boden": "boden_spilunke",
        "moebel": [bild(1, 0.0), bild(2, 1.0), kaputt]}}});
    let ids = |w: &Wohnungen| -> Vec<String> {
        let st = &w.eintraege["a"];
        st.moebel.iter().map(|m| m.motiv.clone()).collect()
    };
    let eins = ids(&lesen(&raw));
    assert_eq!(eins, ids(&lesen(&raw)), "same at every start");
    assert_eq!(eins[0], "pixel_tram");
    assert_eq!(eins.iter().collect::<BTreeSet<_>>().len(), 3);
}

/// The 40 motifs homes were filled from before the hidden ones came, tried in the old way.
#[test]
fn hidden_pictures_never_hang_by_themselves() {
    let alt = &motive()[..40];
    assert!(alt.iter().all(|m| m.gruppe != "fund"));
    assert!(motive()[40..].iter().all(|m| m.gruppe == "fund"));
    let k = katalog();
    for (teil, r) in k["rahmen"].as_object().expect("frames") {
        let liste: Vec<&str> = alt
            .iter()
            .filter(|m| r["format"] == m.format)
            .map(|m| m.id.as_str())
            .collect();
        let ab = liste
            .iter()
            .position(|id| r["motiv"] == *id)
            .expect("start");
        let mut soll: Vec<&str> = (0..liste.len())
            .map(|i| liste[(ab + i) % liste.len()])
            .collect();
        soll.extend([liste[ab]; 3]);
        let moebel: Vec<Value> = (0..soll.len())
            .map(|n| json!({"uid": format!("m{n}"), "teil": teil, "x": -3.41, "y": 1.4, "z": 0.0, "rot": 1, "wand": "-x"}))
            .collect();
        let raw = json!({"eintraege": {"a": {"typ": TYP, "masse": 9, "rev": 1, "naechste_id": 99,
            "wand": "wand_spilunke", "boden": "boden_spilunke", "moebel": moebel}}});
        let w = lesen(&raw);
        let ist: Vec<&str> = w.eintraege["a"]
            .moebel
            .iter()
            .map(|m| m.motiv.as_str())
            .collect();
        assert_eq!(ist, soll, "{teil}");
    }
}

#[test]
fn hidden_pictures_can_be_chosen() {
    let mut w = Wohnungen::default();
    let st = tun(&mut w, rahmen_setzen("wandbild_solide", 2.5)).expect("placed");
    let uid = st.last().expect("frame").0.clone();
    let st = tun(
        &mut w,
        json!({"art": "motiv", "uid": uid, "motiv": "fund_seerosen"}),
    );
    assert_eq!(st.expect("fits").last().expect("frame").1, "fund_seerosen");
}
