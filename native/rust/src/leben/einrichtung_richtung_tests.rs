//! Every furnishing the game brings along stands the right way round, and chairs go under tables.

use serde_json::json;

use super::*;
use crate::interior::furnish::furnish;
use crate::leben::einrichtung::{self, Stueck};
use crate::leben::einrichtung_pakete as pakete;
use crate::leben::moebel_katalog as kat;

fn stueck(teil: &str, x: f64, z: f64, rot: i64) -> Stueck {
    einrichtung::lesen_stueck(
        &json!({"uid": "m1", "teil": teil, "x": x, "y": 0.25, "z": z, "rot": rot}),
    )
    .unwrap()
}

/// Pieces with a front that matters: one sits or lies on them.
fn hat_front(teil: &str) -> bool {
    ist_stuhl(teil)
        || ["sofa_", "sessel_", "bett_", "toilette_"]
            .iter()
            .any(|p| teil.starts_with(p))
}

/// Chairs at a table look at it, everything else looks into the room (half sizes `rx`, `rz`).
fn richtig(wo: &str, moebel: &[Stueck], rx: f64, rz: f64) {
    for m in moebel.iter().filter(|m| hat_front(&m.teil)) {
        let (vx, vz) = vorn(m.rot);
        let tisch = moebel.iter().filter(|_| ist_stuhl(&m.teil)).find(|t| {
            let def = kat::moebel_by_id(&t.teil).unwrap();
            let (hx, hz) = half_size(def, t.rot);
            ist_tisch(def) && (t.x - m.x).abs() < hx + 0.5 && (t.z - m.z).abs() < hz + 0.5
        });
        if let Some(t) = tisch {
            let (dx, dz) = (t.x - m.x, t.z - m.z);
            assert!(
                dx * vx + dz * vz > 0.7 * dx.hypot(dz),
                "{wo}: {m:?} looks away from {t:?}"
            );
            continue;
        }
        let platz = |x: f64, z: f64| if x == 0.0 { rz - m.z * z } else { rx - m.x * x };
        assert!(
            platz(vx, vz) > platz(-vx, -vz),
            "{wo}: {m:?} looks at the wall"
        );
    }
}

#[test]
fn everything_the_game_furnishes_looks_the_right_way() {
    for r in kat::RAEUME {
        let st = einrichtung::standard_stand(r.typ);
        richtig(r.typ, &st.moebel, r.breite * 0.5, r.tiefe * 0.5);
    }
    for p in pakete::PAKETE {
        richtig(p.0, &pakete::vorlage(p.0).unwrap().moebel, 2.0, 2.0);
    }
}

#[test]
fn chairs_in_empty_pubs_look_at_their_table() {
    let mut n = 0;
    for rect in [
        [-4.5, -2.0, 4.5, 2.75],
        [-6.0, -4.0, 6.0, 4.0],
        [-3.0, -4.9, 3.0, -1.0],
    ] {
        let pieces = furnish(rect, 2.0, true);
        for c in pieces.iter().filter(|p| p.part == "stuhl") {
            n += 1;
            let (vx, vz) = vorn(c.turns);
            let near = pieces.iter().filter(|p| p.part == "tisch").any(|t| {
                let (dx, dz) = (t.x - c.x, t.z - c.z);
                dx.hypot(dz) < 1.2 && dx * vx + dz * vz > 0.9 * dx.hypot(dz)
            });
            assert!(near, "{c:?} looks away from the table");
        }
    }
    assert!(n >= 6, "{n} chairs");
}

#[test]
fn a_chair_goes_under_the_table_it_looks_at() {
    let geht = |teil: &str, stuhl: (f64, f64, i64), rot: i64| {
        let (t, s) = (
            stueck(teil, 0.0, 0.0, rot),
            stueck("stuhl_holz", stuhl.0, stuhl.1, stuhl.2),
        );
        let (td, sd) = (
            kat::moebel_by_id(teil).unwrap(),
            kat::moebel_by_id("stuhl_holz").unwrap(),
        );
        let eins = untergeschoben((&t, td), (&s, sd));
        assert_eq!(eins, untergeschoben((&s, sd), (&t, td)));
        eins
    };
    assert!(geht("esstisch_oval", (0.4, 0.55, 0), 0));
    assert!(geht("esstisch_oval", (-0.4, -0.55, 2), 0));
    assert!(geht("esstisch_oval", (0.95, 0.0, 1), 0), "at its end");
    assert!(geht("esstisch_oval", (0.55, 0.4, 1), 1), "turned table");
    assert!(!geht("esstisch_oval", (0.4, 0.55, 2), 0), "back first");
    assert!(!geht("esstisch_oval", (0.4, 0.4, 0), 0), "too deep");
    assert!(!geht("esstisch_oval", (0.85, 0.55, 0), 0), "into the leg");
    assert!(geht("schreibtisch_holz", (0.0, -0.45, 2), 0));
    assert!(
        !geht("schreibtisch_holz", (0.0, 0.45, 0), 0),
        "a desk from behind"
    );
    assert!(!geht("nachttisch_offen", (0.0, 0.35, 0), 0));
    assert!(!geht("cafetisch_niedrig", (0.0, 0.4, 0), 0), "too low");
}

#[test]
fn old_starter_homes_are_turned_once() {
    let mut alt = einrichtung::standard_stand("innen/wohnen/loft");
    let tisch = alt
        .moebel
        .iter()
        .find(|m| m.teil == "tisch_schrott")
        .unwrap()
        .z;
    for m in &mut alt.moebel {
        match m.teil.as_str() {
            "stuhl_schrott" => (m.z, m.rot) = (tisch - 0.8, 0),
            "toilette_schrott" => m.rot = 2,
            _ => {}
        }
    }
    let w = einrichtung::lesen(&json!({"eintraege": {"p1": alt}}));
    let st = &w.eintraege["p1"];
    let r = kat::raum(&st.typ);
    richtig("old", &st.moebel, r.breite * 0.5, r.tiefe * 0.5);
    assert_eq!(einrichtung::lesen(&json!(w)), w);
}
