//! Things at the kerb a parked car must not stand on (lamps, trees, benches, signal
//! poles, doorways): a spot is dropped when one of their points lies in its footprint.

use std::collections::HashMap;

use super::netz::Punkt;
use super::parken::Stellplatz;

/// Half length and half width of a parked car plus room for poles and doors, in m.
const LAENGE: f64 = 2.8;
const BREITE: f64 = 1.45;
/// Grid cell of the lookup in m (larger than [`LAENGE`]).
const ZELLE: f64 = 8.0;

/// The points sorted into cells.
pub struct Sperre {
    zellen: HashMap<(i64, i64), Vec<Punkt>>,
}

fn zelle(p: Punkt) -> (i64, i64) {
    ((p.0 / ZELLE).floor() as i64, (p.1 / ZELLE).floor() as i64)
}

impl Sperre {
    pub fn neu(punkte: &[Punkt]) -> Self {
        let mut zellen: HashMap<(i64, i64), Vec<Punkt>> = HashMap::new();
        for &p in punkte {
            zellen.entry(zelle(p)).or_default().push(p);
        }
        Self { zellen }
    }

    /// Does a point lie inside the footprint of `p`?
    pub fn versperrt(&self, p: &Stellplatz) -> bool {
        let dir = (p.yaw.sin(), p.yaw.cos());
        let (cx, cz) = zelle((p.x, p.z));
        (-1..=1)
            .flat_map(|dx| (-1..=1).map(move |dz| (cx + dx, cz + dz)))
            .filter_map(|c| self.zellen.get(&c))
            .flatten()
            .any(|&q| {
                let d = (q.0 - p.x, q.1 - p.z);
                (d.0 * dir.0 + d.1 * dir.1).abs() < LAENGE
                    && (d.1 * dir.0 - d.0 * dir.1).abs() < BREITE
            })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn platz(x: f64, z: f64, yaw: f64) -> Stellplatz {
        Stellplatz {
            x,
            z,
            yaw,
            k: 3,
            r: 0.0,
            art: 0,
        }
    }

    #[test]
    fn a_post_in_the_footprint_blocks() {
        let s = Sperre::neu(&[(10.0, 1.0)]);
        assert!(s.versperrt(&platz(10.0, 0.0, 0.0)), "along the car");
        assert!(
            s.versperrt(&platz(10.0, 0.0, std::f64::consts::FRAC_PI_2)),
            "beside it"
        );
        assert!(!s.versperrt(&platz(20.0, 0.0, 0.0)), "far away");
        assert!(
            !s.versperrt(&platz(10.0, 4.0, std::f64::consts::FRAC_PI_2)),
            "past its side"
        );
    }
}
