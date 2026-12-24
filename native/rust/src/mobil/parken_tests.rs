//! Tests of the kerbside spots (`parken.rs`).

use serde_json::json;

use super::netz::tests::gitter;
use super::netz::{Netz, abstand};
use super::parken::*;

const SEED: u64 = 42;

#[test]
fn the_same_map_gives_the_same_spots() {
    let netz = gitter();
    let a = plaetze(&netz, &[], SEED);
    assert!(a.len() > 50, "{}", a.len());
    assert_eq!(a, plaetze(&netz, &[], SEED));
    let b = plaetze(&netz, &[], SEED + 1);
    assert_eq!(a.len(), b.len(), "the seed only changes ranks");
    assert!(a.iter().zip(&b).any(|(p, q)| p.r != q.r));
}

#[test]
fn spots_stand_at_the_kerb_beside_the_lane() {
    let netz = gitter();
    for p in plaetze(&netz, &[], SEED) {
        let l = netz.lage((p.x, p.z)).unwrap();
        assert!((l.abstand - (4.0 + AM_RAND)).abs() < 0.11, "{p:?}");
        // Facing along the road: the yaw is a multiple of 90° on the grid.
        let q = p.yaw / std::f64::consts::FRAC_PI_2;
        assert!((q - q.round()).abs() < 1e-6, "{p:?}");
    }
}

#[test]
fn junctions_stay_clear() {
    let netz = gitter();
    for p in plaetze(&netz, &[], SEED) {
        for (n, &k) in netz.knoten.iter().enumerate() {
            let near = abstand(k, (p.x, p.z));
            let min = if netz.an[n].len() >= 3 { 13.0 } else { 6.0 };
            assert!(near > min, "{p:?} is {near} m from node {n}");
        }
    }
}

#[test]
fn spots_do_not_overlap() {
    let s = plaetze(&gitter(), &[], SEED);
    for (i, a) in s.iter().enumerate() {
        for b in &s[i + 1..] {
            assert!(abstand((a.x, a.z), (b.x, b.z)) >= ABSTAND_PLATZ - 0.2);
        }
    }
}

#[test]
fn stations_and_stops_stay_clear() {
    let netz = gitter();
    let frei = [(50.0, 0.0), (100.0, 150.0)];
    let s = plaetze(&netz, &frei, SEED);
    assert!(s.len() < plaetze(&netz, &[], SEED).len());
    for p in &s {
        for f in frei {
            assert!(abstand(f, (p.x, p.z)) >= 14.0, "{p:?}");
        }
    }
}

#[test]
fn no_spot_under_or_on_a_crossing_bridge() {
    let mut knoten: Vec<_> = (0..2).map(|i| json!([i as f64 * 200.0, 0.0])).collect();
    knoten.push(json!([100.0, -100.0]));
    knoten.push(json!([100.0, 100.0]));
    let kanten = json!([
        {"a": 0, "b": 1, "klasse": 3, "breite": 8.0, "punkte": []},
        {"a": 2, "b": 3, "klasse": 2, "breite": 9.0, "punkte": []},
    ]);
    let netz = Netz::lesen(&json!({"knoten": knoten, "kanten": kanten}));
    let s = plaetze(&netz, &[], SEED);
    assert!(!s.is_empty());
    for p in &s {
        let near_bridge = (p.x - 100.0).abs() < 4.5 + 2.5 && p.z.abs() < 10.0;
        let near_road = p.z.abs() < 4.0 + 2.5 && (p.x - 100.0).abs() < 10.0;
        assert!(!near_bridge && !near_road, "{p:?}");
    }
}

#[test]
fn bends_get_no_spot() {
    let knoten = json!([[0.0, 0.0], [200.0, 0.0]]);
    let kanten = json!([{"a": 0, "b": 1, "klasse": 3, "breite": 8.0,
        "punkte": [[0.0, 0.0], [100.0, 0.0], [100.0, 1.0], [100.0, 60.0], [200.0, 0.0]]}]);
    let netz = Netz::lesen(&json!({"knoten": knoten, "kanten": kanten}));
    for p in plaetze(&netz, &[], SEED) {
        assert!(abstand((100.0, 0.0), (p.x, p.z)) > 6.0, "{p:?}");
    }
}

#[test]
fn quiet_streets_fill_at_night_main_roads_by_day() {
    assert!(anteil(3, 2.0) > anteil(3, 12.0));
    assert!(anteil(0, 12.0) > anteil(0, 2.0));
    assert!((anteil(3, 6.0) - (anteil(3, 5.0) + anteil(3, 7.0)) / 2.0).abs() < 1e-9);
    assert_eq!(anteil(2, 25.0), anteil(2, 1.0));
    let s = plaetze(&gitter(), &[], SEED);
    let nacht = s.iter().filter(|p| belegt(p, 2.0, STANDARD_DICHTE)).count();
    let tag = s
        .iter()
        .filter(|p| belegt(p, 12.0, STANDARD_DICHTE))
        .count();
    assert!(nacht > tag && tag > 0, "{nacht} {tag}");
}

#[test]
fn the_free_spot_is_never_taken() {
    let s = plaetze(&gitter(), &[], SEED);
    let p = freier_bei(&s, (100.0, 100.0), 80.0, STANDARD_DICHTE, &[]).unwrap();
    assert!(nie_belegt(p, STANDARD_DICHTE));
    assert!((0..24).all(|h| !belegt(p, f64::from(h), STANDARD_DICHTE)));
    let da = [(p.x, p.z)];
    let q = freier_bei(&s, (100.0, 100.0), 80.0, STANDARD_DICHTE, &da).unwrap();
    assert!(abstand((p.x, p.z), (q.x, q.z)) > 5.0, "a car stands there");
    assert!(freier_bei(&s, (5_000.0, 0.0), 80.0, STANDARD_DICHTE, &[]).is_none());
}

#[test]
fn the_server_density_scales_the_shares() {
    let s = plaetze(&gitter(), &[], SEED);
    let count = |d: f64| s.iter().filter(|p| belegt(p, 2.0, d)).count();
    assert_eq!(count(0.0), 0, "parking off by density");
    assert!(count(30.0) < count(STANDARD_DICHTE) && count(STANDARD_DICHTE) < count(100.0));
    assert_eq!(anteil_bei(3, 2.0, 100.0), 1.0, "at most every spot");
    assert_eq!(anteil_bei(3, 2.0, f64::NAN), anteil(3, 2.0));
    assert!(
        freier_bei(&s, (100.0, 100.0), 500.0, 100.0, &[]).is_none(),
        "none free at 100 %"
    );
}
