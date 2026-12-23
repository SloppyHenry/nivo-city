//! Tests of `einrichtung_zuschnitt.rs`.

use super::*;
use crate::leben::einrichtung::standard_stand;
use crate::leben::wohnung_raum::{plan, typ_mit_masse};

fn flat() -> WohnungStand {
    standard_stand(&typ_mit_masse("altstadt/haus_a@10,20#2.1", 14.0, 11.0))
}

/// Two triangles of an axis-aligned rectangle facing `n`.
fn flaeche_netz(a: Punkt, u: Punkt, v: Punkt, n: Punkt) -> Blatt {
    let p = |s: f64, t: f64| [0, 1, 2].map(|k| a[k] + u[k] * s + v[k] * t);
    Blatt {
        ecken: vec![
            p(0., 0.),
            p(1., 0.),
            p(1., 1.),
            p(0., 0.),
            p(1., 1.),
            p(0., 1.),
        ],
        normalen: vec![n; 6],
    }
}

fn groesse(b: &Blatt) -> f64 {
    b.ecken.as_chunks::<3>().0.iter().map(|d| flaeche(d)).sum()
}

#[test]
fn a_floor_sheet_is_exactly_its_room() {
    let mut st = flat();
    let g = plan(&st.typ).unwrap();
    let (w, d) = (g.breite, g.tiefe);
    let netz = flaeche_netz(
        [-w / 2., 0., -d / 2.],
        [w, 0., 0.],
        [0., 0., d],
        [0., 1., 0.],
    );
    assert!(
        blaetter(&st, "boden", &netz).is_empty(),
        "nothing of its own"
    );
    st.flaechen.insert("boden:r1".into(), "boden_beton".into());
    let out = blaetter(&st, "boden", &netz);
    let raum = bereiche(&st).raeume[1].flaeche();
    assert!((groesse(&out["boden_beton"]) - raum).abs() < 1e-3);
    assert!(
        out["boden_beton"]
            .ecken
            .iter()
            .all(|p| (p[1] - VOR).abs() < 1e-9)
    );
    assert!(blaetter(&st, "decke", &netz).is_empty());
}

#[test]
fn the_ceiling_of_the_whole_home_leaves_a_plain_room_out() {
    let mut st = flat();
    let g = plan(&st.typ).unwrap();
    let (w, d) = (g.breite, g.tiefe);
    let netz = flaeche_netz(
        [-w / 2., 3., -d / 2.],
        [w, 0., 0.],
        [0., 0., d],
        [0., -1., 0.],
    );
    st.decke = "decke_holz".into();
    let ganz = groesse(&blaetter(&st, "decke", &netz)["decke_holz"]);
    st.flaechen
        .insert("decke:r1".into(), flaechen::DECKE.into());
    let rest = groesse(&blaetter(&st, "decke", &netz)["decke_holz"]);
    let raum = bereiche(&st).raeume[1].flaeche();
    assert!((ganz - rest - raum).abs() < 1e-3);
}

#[test]
fn a_wall_sheet_covers_only_the_side_in_its_room() {
    let mut st = flat();
    let b = bereiche(&st);
    // The wall between two rooms along the windows, from both sides.
    let w = b
        .waende
        .iter()
        .find(|w| w.n[0] > 0.5 && w.strecken[0][0].abs() < 6.5 && w.laenge() > 2.0)
        .expect("inner wall");
    let s = w.strecken[0];
    st.flaechen.insert(w.key.clone(), "wand_ziegel".into());
    let seite = |dx: f64| {
        flaeche_netz(
            [s[0] + dx * 0.05, 0., -20.],
            [0., 3., 0.],
            [0., 0., 40.],
            [dx, 0., 0.],
        )
    };
    let vorn = blaetter(&st, "wand", &seite(1.0));
    let laenge: f64 = w.strecken.iter().map(|t| t[3] - t[1]).sum();
    assert!((groesse(&vorn["wand_ziegel"]) - 3.0 * laenge).abs() < 1e-3);
    assert!(blaetter(&st, "wand", &seite(-1.0)).is_empty(), "other room");
}
