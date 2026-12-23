//! Tests of `einrichtung_bereiche.rs`.

use super::*;
use crate::leben::einrichtung::standard_stand;
use crate::leben::wohnung_raum::typ_mit_masse;

const HAEUSER: [&str; 3] = [
    "altstadt/haus_a@10,20#2.1",
    "altstadt/haus_b@40,8#1.3",
    "neontal/turm@5,5#9.2",
];

fn alle() -> Vec<WohnungStand> {
    let mut out = Vec::new();
    for adr in HAEUSER {
        for (b, t) in [(6.0, 7.0), (9.0, 11.0), (14.0, 11.0), (25.0, 14.0)] {
            out.push(standard_stand(&typ_mit_masse(adr, b, t)));
        }
    }
    // Whole houses with two and three storeys.
    for adr in ["vorort/haus@1,2#0.2", "vorort/haus@7,2#0.3"] {
        let st = standard_stand(&typ_mit_masse(adr, 10.0, 12.0));
        assert!(bereiche(&st).etage > 2.0, "{adr} has storeys");
        out.push(st);
    }
    out
}

#[test]
fn the_rooms_cover_the_whole_floor_once() {
    for st in alle() {
        let r = crate::leben::moebel_katalog::raum(&st.typ);
        let b = bereiche(&st);
        let etagen = b.raeume.iter().map(|r| r.ebene).max().unwrap() + 1;
        let summe: f64 = b.raeume.iter().map(Raum::flaeche).sum();
        let ganz = r.breite * r.tiefe * etagen as f64;
        assert!(
            (summe - ganz).abs() < 0.02 * ganz,
            "{}: {summe} of {ganz}",
            st.typ
        );
    }
}

#[test]
fn every_room_has_walls_facing_into_it() {
    let mut keys = std::collections::BTreeSet::new();
    for st in alle() {
        let b = bereiche(&st);
        for r in &b.raeume {
            let seiten = b.waende.iter().filter(|w| w.raum == Some(r.nr)).count();
            assert!(
                seiten >= 2 || b.etage > 0.0,
                "{} {}: {seiten}",
                st.typ,
                r.name
            );
        }
        for w in &b.waende {
            assert!(
                keys.insert((st.typ.clone(), w.key.clone())),
                "{} twice",
                w.key
            );
            let s = w.strecken[0];
            let (mx, mz) = ((s[0] + s[2]) * 0.5, (s[1] + s[3]) * 0.5);
            let raum = &b.raeume[w.raum.unwrap()];
            assert!(raum.hat(mx + w.n[0] * 0.1, mz + w.n[1] * 0.1), "{}", w.key);
        }
    }
}

#[test]
fn an_authored_home_is_one_room_with_four_walls_and_its_own_walls() {
    let st = standard_stand("innen/wohnen/einzimmer");
    let b = bereiche(&st);
    assert_eq!(b.raeume.len(), 1);
    assert_eq!(b.waende.iter().filter(|w| !w.eigen()).count(), 4);
    let eigene: Vec<_> = b.waende.iter().filter(|w| w.eigen()).collect();
    assert_eq!(eigene.len(), 2 * st.waende.len());
    assert!(!eigene.is_empty() && eigene.iter().all(|w| w.raum == Some(0)));
}
