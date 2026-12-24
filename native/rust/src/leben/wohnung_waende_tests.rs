use serde_json::{Value, json};

use super::super::einrichtung::{Wohnungen, anwenden, lesen, sicherstellen, standard_stand};
use super::super::einrichtung_probe::probieren;
use super::*;

const EINZIMMER: &str = "innen/wohnen/einzimmer";
const LOFT: &str = "innen/wohnen/loft";
const PENTHOUSE: &str = "innen/wohnen/penthouse";
const WAND: &str = "Dort steht eine Wand";
/// A spot inside a fixed wall of each home.
const IN_DER_WAND: [(&str, f64, f64); 4] = [
    (EINZIMMER, 1.45, 3.4),
    (LOFT, -4.0, 2.45),
    (PENTHOUSE, 3.45, 4.5),
    (PENTHOUSE, 0.0, 6.05),
];

fn leer(typ: &str) -> Wohnungen {
    let mut w = Wohnungen::default();
    let st = sicherstellen(&mut w, "a", typ);
    st.moebel.clear();
    st.waende.clear();
    w
}

fn tun(w: &mut Wohnungen, typ: &str, a: Value) -> Result<WohnungStand, &'static str> {
    anwenden(w, "a", typ, &a, 100_000).map(|r| r.stand)
}

fn stuhl(x: f64, z: f64) -> Value {
    json!({"art": "setzen", "teil": "stuhl_holz", "x": x, "z": z})
}

/// A home with chair `m1` in the wall, as stored before the rule.
fn bestand(typ: &str, x: f64, z: f64) -> Wohnungen {
    lesen(&json!({"eintraege": {"a": {
        "typ": typ, "masse": 2, "rev": 3, "naechste_id": 9,
        "wand": "wand_beton", "boden": "boden_spilunke",
        "moebel": [{"uid": "m1", "teil": "stuhl_holz", "x": x, "y": 0.05, "z": z, "rot": 0}],
    }}}))
}

#[test]
fn nothing_new_is_put_into_a_fixed_wall() {
    for (typ, x, z) in IN_DER_WAND {
        let mut w = leer(typ);
        assert_eq!(tun(&mut w, typ, stuhl(x, z)).err(), Some(WAND), "{typ}");
        assert!(w.eintraege["a"].moebel.is_empty(), "{typ}: nothing stays");
        let stand = json!(w.eintraege["a"]);
        let p = probieren(&stand, &stuhl(x, z), 1000, &Value::Null);
        assert_eq!(p.fehler, WAND, "the editor says why");
    }
}

#[test]
fn beside_the_wall_and_in_doorways_there_is_room() {
    for (typ, x, z) in [
        (EINZIMMER, 1.1, 3.4),
        (EINZIMMER, 2.5, 2.45),
        (LOFT, 0.0, 2.45),
        (PENTHOUSE, 3.05, 4.5),
        (PENTHOUSE, -2.45, 1.95),
        (PENTHOUSE, 0.0, 7.0),
    ] {
        let mut w = leer(typ);
        tun(&mut w, typ, stuhl(x, z)).unwrap_or_else(|e| panic!("{typ} {x} {z}: {e}"));
    }
}

#[test]
fn nothing_is_moved_into_a_fixed_wall() {
    for (typ, x, z) in IN_DER_WAND {
        let mut w = leer(typ);
        let st = tun(&mut w, typ, stuhl(0.0, 0.0)).expect("free spot");
        let uid = st.moebel[0].uid.clone();
        let a = json!({"art": "bewegen", "uid": uid, "x": x, "z": z});
        assert_eq!(tun(&mut w, typ, a).err(), Some(WAND), "{typ}");
        let m = &w.eintraege["a"].moebel[0];
        assert_eq!((m.x, m.z), (0.0, 0.0), "{typ}: stays where it was");
    }
}

#[test]
fn pieces_already_in_a_wall_stay_and_block_nothing() {
    for (typ, x, z) in IN_DER_WAND {
        let mut w = bestand(typ, x, z);
        let ort = |s: &WohnungStand| {
            let m = s
                .moebel
                .iter()
                .find(|m| m.uid == "m1")
                .expect("still there");
            (m.x, m.z)
        };
        assert_eq!(ort(&w.eintraege["a"]), (x, z), "{typ}: loading keeps it");
        let st = tun(&mut w, typ, stuhl(0.0, 0.0)).expect("other pieces can be placed");
        assert_eq!(ort(&st), (x, z), "{typ}");
        let farbe = json!({"art": "bewegen", "uid": "m1", "x": x, "z": z, "farbe": "cyan"});
        tun(&mut w, typ, farbe).expect("a new colour on the spot");
        let weiter = json!({"art": "bewegen", "uid": "m1", "x": x + 0.05, "z": z});
        assert_eq!(tun(&mut w, typ, weiter).err(), Some(WAND), "{typ}");
        let raus = json!({"art": "bewegen", "uid": "m1", "x": 1.0, "z": 0.0});
        assert_eq!(ort(&tun(&mut w, typ, raus).expect("out of it")), (1.0, 0.0));
    }
}

#[test]
fn a_sale_taken_back_puts_the_piece_where_it_was() {
    let mut w = bestand(LOFT, -4.0, 2.45);
    tun(&mut w, LOFT, json!({"art": "entfernen", "uid": "m1"})).expect("sold");
    let a = json!({"art": "zuruecknehmen", "ziel": "m1"});
    let st = tun(&mut w, LOFT, a).expect("back again");
    assert_eq!((st.moebel[0].x, st.moebel[0].z), (-4.0, 2.45));
}

#[test]
fn old_sizes_are_converted_without_clearing_the_walls() {
    let mut raw = json!(bestand(LOFT, 0.0, 0.0));
    // In the old loft (8 x 10 m) this spot ends up in the divider.
    raw["eintraege"]["a"]["masse"] = json!(1);
    raw["eintraege"]["a"]["moebel"][0]["x"] = json!(-2.5);
    raw["eintraege"]["a"]["moebel"][0]["z"] = json!(0.95);
    let w = lesen(&raw);
    let st = &w.eintraege["a"];
    assert_eq!((st.moebel[0].x, st.moebel[0].z), (-4.0, 2.45));
    assert!(w.lager.is_empty(), "nothing goes into the storage");
}

#[test]
fn a_gap_broken_into_the_wall_is_free() {
    let mut w = leer(LOFT);
    let a = json!({"art": "wand_abreissen", "x0": -4.6, "z0": 2.45, "x1": -3.4, "z1": 2.45});
    tun(&mut w, LOFT, a).expect("broken through");
    tun(&mut w, LOFT, stuhl(-4.0, 2.45)).expect("room in the gap");
    assert_eq!(tun(&mut w, LOFT, stuhl(-5.2, 2.45)).err(), Some(WAND));
}

#[test]
fn lamps_hang_over_dividers_but_not_in_walls() {
    let lampe =
        |x: f64, z: f64| json!({"art": "setzen", "teil": "pendelleuchte_kugel", "x": x, "z": z});
    tun(&mut leer(LOFT), LOFT, lampe(-4.0, 2.45)).expect("above the divider");
    for (typ, x, z) in [(EINZIMMER, 2.5, 2.45), (PENTHOUSE, -2.45, 1.95)] {
        assert_eq!(tun(&mut leer(typ), typ, lampe(x, z)).err(), Some(WAND));
    }
}

#[test]
fn starter_furniture_keeps_clear_of_the_walls() {
    for r in kat::RAEUME {
        let st = standard_stand(r.typ);
        let sperren = sperren(&st);
        for m in &st.moebel {
            assert!(!e::in_wand(&sperren, m), "{} {} in a wall", r.typ, m.teil);
        }
    }
}
