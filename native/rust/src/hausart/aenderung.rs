//! What a change of the map means for its houses: the map editor asks which places may have
//! turned from shop to home or back, and settles only the houses there anew.

use std::collections::{BTreeSet, HashSet};

use super::lage::Rund;
use super::standort::{Strassen, Stueck};

/// From this far a house sees a change (m): the green bank behind it plus half the house.
const WEIT: f32 = 140.0;
/// Changed water is gathered in squares of this edge (m).
const GROB: f32 = 32.0;

/// Smallest and largest corner (xz).
type Kasten = [[f32; 2]; 2];

/// Two pieces with the same key mean the same for every house.
fn schluessel(s: &Stueck) -> ([u32; 4], u8, bool) {
    let ort = [s.a[0], s.a[1], s.b[0], s.b[1]].map(f32::to_bits);
    (ort, s.klasse as u8, s.platz)
}

fn um(p: [f32; 2], q: [f32; 2], r: f32) -> Kasten {
    [
        [p[0].min(q[0]) - r, p[1].min(q[1]) - r],
        [p[0].max(q[0]) + r, p[1].max(q[1]) + r],
    ]
}

/// What `a` has and `b` has not.
fn nur_in(a: &Strassen, b: &Strassen, out: &mut Vec<Kasten>) {
    let andere: HashSet<_> = b.stuecke.iter().map(schluessel).collect();
    let neu = (a.stuecke.iter()).filter(|s| !andere.contains(&schluessel(s)));
    out.extend(neu.map(|s| um(s.a, s.b, 0.0)));
    let gleich = |p: &Rund, q: &Rund| p.mitte == q.mitte && p.radius == q.radius;
    let neu = (a.plaetze.iter()).filter(|p| !b.plaetze.iter().any(|q| gleich(p, q)));
    out.extend(neu.map(|p| um(p.mitte, p.mitte, p.radius)));
    let grob: HashSet<[i32; 2]> = (a.wasser.nasse())
        .filter(|p| !b.wasser.nass(*p))
        .map(|p| p.map(|v| (v / GROB).floor() as i32))
        .collect();
    out.extend(grob.into_iter().map(|g| {
        let von = g.map(|v| v as f32 * GROB);
        um(von, von.map(|v| v + GROB), 0.0)
    }));
}

/// Squares with the edge `kante` (index x, z) in which a house may stand differently with `neu`
/// than with `alt`.
pub fn betroffen(alt: &Strassen, neu: &Strassen, kante: f32) -> BTreeSet<(i32, i32)> {
    let mut kaesten = Vec::new();
    nur_in(alt, neu, &mut kaesten);
    nur_in(neu, alt, &mut kaesten);
    let mut out = BTreeSet::new();
    for [von, bis] in kaesten {
        let reihe = |i: usize| {
            let feld = |v: f32| (v / kante).floor() as i32;
            feld(von[i] - WEIT)..=feld(bis[i] + WEIT)
        };
        out.extend(reihe(0).flat_map(|x| reihe(1).map(move |z| (x, z))));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::super::lage::Wasser;
    use super::super::standort::Klasse;
    use super::*;

    const KANTE: f32 = 120.0;
    const LINIE: [[f32; 2]; 2] = [[1010.0, 1010.0], [1100.0, 1010.0]];

    fn stadt(klasse: Klasse, name: &str) -> Strassen {
        let mut s = Strassen::default();
        s.dazu(Klasse::Grid, "", &[[-900.0, 0.0], [900.0, 0.0]]);
        s.dazu(klasse, name, &LINIE);
        s
    }

    #[test]
    fn only_places_near_the_change_are_asked_again() {
        let alt = stadt(Klasse::Lane, "");
        assert!(betroffen(&alt, &stadt(Klasse::Lane, "Efeuweg"), KANTE).is_empty());
        let ort = betroffen(&alt, &stadt(Klasse::Main, ""), KANTE);
        assert!(ort.contains(&(8, 8)) && ort.len() <= 16, "{ort:?}");
        let umbenannt = betroffen(&alt, &stadt(Klasse::Lane, "Efeuplatz"), KANTE);
        assert_eq!(ort, umbenannt);
        let mut ohne = Strassen::default();
        ohne.dazu(Klasse::Grid, "", &[[-900.0, 0.0], [900.0, 0.0]]);
        assert_eq!(ort, betroffen(&alt, &ohne, KANTE), "street gone");
    }

    #[test]
    fn squares_and_water_count_too() {
        let alt = stadt(Klasse::Lane, "");
        let mut neu = stadt(Klasse::Lane, "");
        neu.plaetze.push(Rund {
            mitte: [-600.0, -600.0],
            radius: 20.0,
        });
        let ort = betroffen(&alt, &neu, KANTE);
        assert!(ort.contains(&(-5, -5)) && ort.len() <= 16, "{ort:?}");
        let mut neu = stadt(Klasse::Lane, "");
        let mut zellen = vec![0; 100 * 100];
        zellen[50 * 100 + 50] = 1;
        neu.wasser = Wasser::neu(&zellen, 100, [-200.0, -200.0], 4.0);
        let ort = betroffen(&alt, &neu, KANTE);
        assert!(ort.contains(&(0, 0)) && ort.len() <= 16, "{ort:?}");
        assert_eq!(ort, betroffen(&neu, &alt, KANTE), "and back");
    }
}
