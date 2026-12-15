//! The way of a taxi on the roadway: the route without its off-road start and goal (where the
//! player stands or clicked), the lane offset at every point and where it stops at the kerb.

use serde::Serialize;

use super::netz::{Netz, Punkt};
use super::route::Route;

/// Half the median of a boulevard (`StreetMarkings.MEDIAN_HALF`).
const MEDIAN_HALF: f64 = 1.5;
/// Classes with two lanes per direction (`LaneNet.LANES`): main road and boulevard.
const ZWEISPURIG: [i64; 2] = [0, 1];
const BOULEVARD: i64 = 1;
/// A taxi stopped at the kerb keeps its middle this far inside the roadway edge.
const HALT_INNEN: f64 = 1.1;
/// Route points farther than this from the roadway line are dropped (start and goal off-road).
const AUF_STRASSE: f64 = 0.5;
/// Lane offset when a point lies on no edge.
pub const SPUR_SONST: f64 = 1.8;

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Weg {
    /// Points on the roadway line.
    pub punkte: Vec<[f64; 2]>,
    /// Offset of the right-hand lane from the line at each point, in m.
    pub spuren: Vec<f64>,
    /// Offset of the stop at the kerb at the end; negative: no stop (driving off).
    pub rand: f64,
    pub meter: i64,
}

/// Middle of the outer right-hand lane from the roadway line (`LaneNet.lane_offset`).
pub fn spur(klasse: i64, breite: f64) -> f64 {
    let n = if ZWEISPURIG.contains(&klasse) {
        2.0
    } else {
        1.0
    };
    let innen = if klasse == BOULEVARD {
        MEDIAN_HALF
    } else {
        0.0
    };
    innen + (breite / 2.0 - innen) * (n - 0.5) / n
}

/// Offset of a taxi stopped at the kerb of a roadway `breite` wide.
pub fn am_rand(breite: f64) -> f64 {
    (breite / 2.0 - HALT_INNEN).max(SPUR_SONST.min(breite / 2.0))
}

/// The way along `route`; with `halten` it ends at the kerb.
pub fn weg(netz: &Netz, route: &Route, halten: bool) -> Weg {
    let mut pts: Vec<Punkt> = route.punkte.iter().map(|p| (p[0], p[1])).collect();
    let abseits = |p: Punkt| netz.lage(p).is_some_and(|l| l.abstand > AUF_STRASSE);
    if pts.len() > 2 && abseits(pts[0]) {
        pts.remove(0);
    }
    if pts.len() > 2 && abseits(pts[pts.len() - 1]) {
        pts.pop();
    }
    let breite = |p: Punkt| netz.lage(p).map(|l| &netz.kanten[l.kante]);
    let spuren = pts
        .iter()
        .map(|p| breite(*p).map_or(SPUR_SONST, |k| spur(k.klasse, k.breite)))
        .collect();
    let rand = match (halten, pts.last().and_then(|p| breite(*p))) {
        (true, Some(k)) => am_rand(k.breite),
        (true, None) => SPUR_SONST,
        _ => -1.0,
    };
    Weg {
        punkte: pts.iter().map(|p| [p.0, p.1]).collect(),
        spuren,
        rand,
        meter: route.meter,
    }
}

#[cfg(test)]
mod tests {
    use super::super::netz::tests::gitter;
    use super::super::route::route;
    use super::*;

    #[test]
    fn lanes_follow_the_road_class() {
        assert!(
            (spur(3, 8.0) - 2.0).abs() < 1e-9,
            "grid: middle of the half"
        );
        assert!(
            (spur(0, 16.0) - 6.0).abs() < 1e-9,
            "main road: outer of two lanes"
        );
        assert!(
            (spur(1, 22.0) - (1.5 + 9.5 * 0.75)).abs() < 1e-9,
            "boulevard: beside the median"
        );
        assert!((am_rand(8.0) - 2.9).abs() < 1e-9);
    }

    #[test]
    fn drops_the_off_road_start_and_goal() {
        let netz = gitter();
        let r = route(&netz, (30.0, 9.0), (100.0, 60.0)).unwrap();
        let w = weg(&netz, &r, true);
        assert_eq!(
            w.punkte.len(),
            r.punkte.len() - 1,
            "the start beside the road goes"
        );
        assert_eq!(w.punkte[0], [30.0, 0.0]);
        assert_eq!(w.spuren.len(), w.punkte.len());
        assert!((w.rand - am_rand(8.0)).abs() < 1e-9);
        assert!(weg(&netz, &r, false).rand < 0.0);
    }
}
