//! Taxi stands marked in the map editor: the map's `haltepunkte` of kind `taxi`, each a point on
//! the roadway line and the driving direction whose right-hand kerb gets the stand.

use serde_json::Value;

use super::netz::{Netz, Punkt, an_stelle};
use super::taxi::{Stand, stand_bei};

/// A mark further than this from any edge is dropped, in m.
const MAX_ABSTAND: f64 = 12.0;
/// At most this many marked stands are read.
const MAX_MARKEN: usize = 64;

/// `(point, yaw in rad)` of every taxi mark in `[{art, x, z, rot (degrees)}]`.
pub fn lesen(v: &Value) -> Vec<(Punkt, f64)> {
    v.as_array()
        .into_iter()
        .flatten()
        .filter(|m| m.get("art").and_then(Value::as_str) == Some("taxi"))
        .filter_map(|m| {
            let x = m.get("x")?.as_f64()?;
            let z = m.get("z")?.as_f64()?;
            let rot = m.get("rot").and_then(Value::as_f64).unwrap_or(0.0);
            Some(((x, z), rot.to_radians()))
        })
        .take(MAX_MARKEN)
        .collect()
}

/// The stands at `marken`, in their order; marks off the network are left out.
pub fn staende(netz: &Netz, marken: &[(Punkt, f64)]) -> Vec<Stand> {
    let mut out = Vec::new();
    for &(p, yaw) in marken {
        let Some(lage) = netz.lage(p).filter(|l| l.abstand <= MAX_ABSTAND) else {
            continue;
        };
        let k = &netz.kanten[lage.kante];
        let a = an_stelle(&k.punkte, (lage.weg - 1.0).max(0.0));
        let b = an_stelle(&k.punkte, (lage.weg + 1.0).min(k.laenge));
        let vorwaerts = (b.0 - a.0) * yaw.sin() + (b.1 - a.1) * yaw.cos() >= 0.0;
        let richtung = if vorwaerts { 1.0 } else { -1.0 };
        out.push(stand_bei(netz, lage.kante, lage.weg, richtung, out.len()));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::super::netz::tests::gitter;
    use super::*;
    use serde_json::json;

    #[test]
    fn marked_stands_sit_on_the_chosen_kerb() {
        let netz = gitter();
        let k = &netz.kanten[0];
        let mitte = an_stelle(&k.punkte, k.laenge / 2.0);
        // Edge 0 runs along +x. Driving towards +x (yaw 90°) the right-hand kerb is at +z.
        let v = json!([
            {"art": "taxi", "x": mitte.0, "z": mitte.1, "rot": 90.0},
            {"art": "taxi", "x": mitte.0, "z": mitte.1, "rot": -90.0},
            {"art": "bus", "x": mitte.0, "z": mitte.1, "rot": 0.0},
            {"art": "taxi", "x": 9000.0, "z": 9000.0, "rot": 0.0},
        ]);
        let marken = lesen(&v);
        assert_eq!(marken.len(), 3, "buses are not taxis");
        let s = staende(&netz, &marken);
        assert_eq!(s.len(), 2, "the far mark is dropped");
        assert!(
            s[0].plaetze
                .iter()
                .all(|p| p.z > mitte.1 + k.breite / 2.0 - 0.1)
        );
        assert!(
            s[1].plaetze
                .iter()
                .all(|p| p.z < mitte.1 - k.breite / 2.0 + 0.1)
        );
        assert!((s[0].plaetze[0].yaw - std::f64::consts::FRAC_PI_2).abs() < 1e-6);
        assert_ne!(s[0].id, s[1].id);
    }
}
