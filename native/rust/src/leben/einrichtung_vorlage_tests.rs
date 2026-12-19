use super::*;
use crate::leben::einrichtung::{self as e, Wohnungen};
use crate::leben::einrichtung_pakete as pakete;
use serde_json::json;

const LOFT: &str = "innen/wohnen/loft";
const KLEIN: &str = "innen/wohnen/wg_zimmer";

fn tun(
    w: &mut Wohnungen,
    key: &str,
    typ: &str,
    a: Value,
    bar: i64,
) -> Result<e::Ergebnis, &'static str> {
    e::anwenden(w, key, typ, &a, bar)
}

fn leer(w: &mut Wohnungen, key: &str, typ: &str) {
    let st = e::sicherstellen(w, key, typ);
    st.moebel.clear();
    st.waende.clear();
}

#[test]
fn save_and_apply_takes_from_storage_and_buys_the_rest() {
    let mut w = Wohnungen::default();
    leer(&mut w, "a", LOFT);
    tun(
        &mut w,
        "a",
        LOFT,
        json!({"art": "setzen", "teil": "sessel_blau", "x": 0.0, "z": 0.0}),
        9999,
    )
    .unwrap();
    tun(
        &mut w,
        "a",
        LOFT,
        json!({"art": "setzen", "teil": "stuhl_holz", "x": 1.5, "z": 1.5}),
        9999,
    )
    .unwrap();
    tun(
        &mut w,
        "a",
        LOFT,
        json!({"art": "vorlage_speichern", "name": "Ecke"}),
        0,
    )
    .unwrap();
    let (ziel, typ) = ("a|zweite", LOFT);
    leer(&mut w, ziel, typ);
    w.lager.insert(
        "a".into(),
        vec![crate::leben::moebel_lager::LagerPosten {
            teil: "sessel_blau".into(),
            farbe: "standard".into(),
            anzahl: 1,
        }],
    );
    let probe = tun(
        &mut w,
        ziel,
        typ,
        json!({"art": "vorlage_anwenden", "name": "Ecke", "probe": true}),
        0,
    )
    .unwrap();
    assert_eq!(
        probe.bericht["fehlend"][0]["teil"], "stuhl_holz",
        "{}",
        probe.bericht
    );
    assert!(probe.bericht["fehlend_preis"].as_i64().unwrap() > 0);
    assert!(probe.stand.moebel.is_empty(), "a dry run changes nothing");
    let r = tun(
        &mut w,
        ziel,
        typ,
        json!({"art": "vorlage_anwenden", "name": "Ecke", "kaufen": true}),
        9999,
    )
    .unwrap();
    assert_eq!(
        (
            r.bericht["aus_lager"].as_i64(),
            r.bericht["gekauft"].as_i64()
        ),
        (Some(1), Some(1))
    );
    assert!(r.kosten > 0);
    assert_eq!(r.stand.moebel.len(), 2);
    assert!(crate::leben::moebel_lager::bestand(&r.lager, "sessel_blau") == 0);
}

#[test]
fn what_does_not_fit_a_small_room_is_listed() {
    let mut w = Wohnungen::default();
    leer(&mut w, "a", LOFT);
    tun(
        &mut w,
        "a",
        LOFT,
        json!({"art": "setzen", "teil": "stuhl_holz", "x": 3.0, "z": 4.0}),
        9999,
    )
    .unwrap();
    tun(
        &mut w,
        "a",
        LOFT,
        json!({"art": "vorlage_speichern", "name": "Weit"}),
        0,
    )
    .unwrap();
    leer(&mut w, "b", KLEIN);
    w.vorlagen.insert("b".into(), w.vorlagen["a"].clone());
    let r = tun(
        &mut w,
        "b",
        KLEIN,
        json!({"art": "vorlage_anwenden", "name": "Weit", "kaufen": true}),
        9999,
    )
    .unwrap();
    assert_eq!(r.bericht["passt_nicht"][0], "stuhl_holz");
}

#[test]
fn sharing_copies_to_the_contact_and_packages_sell_with_discount() {
    let mut w = Wohnungen::default();
    leer(&mut w, "a", LOFT);
    tun(
        &mut w,
        "a",
        LOFT,
        json!({"art": "vorlage_speichern", "name": "Leer"}),
        0,
    )
    .unwrap();
    tun(
        &mut w,
        "a",
        LOFT,
        json!({"art": "vorlage_teilen", "name": "Leer", "an": "b"}),
        0,
    )
    .unwrap();
    assert_eq!(w.vorlagen["b"][0].von, "a");
    assert!(
        tun(
            &mut w,
            "a",
            LOFT,
            json!({"art": "vorlage_loeschen", "name": "Nix"}),
            0
        )
        .is_err()
    );
    let p = pakete::preis("gemuetlich");
    assert!(p > 0);
    assert!(
        tun(
            &mut w,
            "a",
            LOFT,
            json!({"art": "paket_kaufen", "paket": "gemuetlich"}),
            p - 1
        )
        .is_err()
    );
    let r = tun(
        &mut w,
        "a",
        LOFT,
        json!({"art": "paket_kaufen", "paket": "gemuetlich"}),
        p,
    )
    .unwrap();
    assert_eq!(r.kosten, p);
    let r = tun(
        &mut w,
        "a",
        LOFT,
        json!({"art": "vorlage_anwenden", "paket": "gemuetlich"}),
        0,
    )
    .unwrap();
    assert_eq!(r.bericht["aus_lager"].as_i64(), Some(5), "{}", r.bericht);
    let back = e::lesen(&json!(w));
    assert_eq!(back.vorlagen["b"][0].name, "Leer");
}
