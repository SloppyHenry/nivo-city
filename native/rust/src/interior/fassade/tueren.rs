//! Is the way in free? Checks the entrances of the metadata (`eingaenge_json`).

use super::haus::{Haus, quer};
use super::{mal, norm, plus};

/// Probe height above the floor (m).
const HUEFTE: f64 = 1.1;
/// Way behind a door that has to be free (m).
const WEG: f64 = 1.2;

/// Entrances with less than half their width free.
pub fn verstellt(haus: &Haus) -> usize {
    haus.liste("eingaenge_json")
        .iter()
        .filter(|d| {
            let zahl = |k: &str, sonst: f64| d[k].as_f64().unwrap_or(sonst);
            let r = |i: usize| d["richtung"][i].as_f64();
            // Blender axes: y to the back becomes -z.
            let hinaus = match (r(0), r(1), r(2)) {
                (Some(x), Some(y), z) => norm([x, z.unwrap_or(0.0), -y]),
                _ => [0.0, 0.0, -1.0],
            };
            let ort = [zahl("x", 0.0), zahl("z", 0.25) + HUEFTE, -zahl("y", 0.0)];
            let breite = zahl("breite_m", 1.0);
            let frei = (-2..=2)
                .filter(|i| {
                    let p = plus(ort, quer(hinaus), breite * f64::from(*i) * 0.2);
                    haus.wand(plus(p, hinaus, 0.5), mal(hinaus, -1.0), WEG + 0.5)
                        .0
                        >= WEG + 0.5
                })
                .count();
            frei < 3
        })
        .count()
}
