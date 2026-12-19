//! One small map per kind of finding, once with the fault and once without.

use super::check;
use super::input::{DRIVABLE, House, Input, Kind, PROFILE, Seg, Start};
use super::water::Water;
use crate::water::river::RiverPoint;

/// Straight street from (x0, z) to (x1, z) on new nodes, flat at height y.
fn street(inp: &mut Input, x0: f32, x1: f32, z: f32, y: f32, flags: i32) {
    let start = inp.pts.len();
    let n = 5;
    for k in 0..=n {
        let t = k as f32 / n as f32;
        inp.pts.push([x0 + (x1 - x0) * t, z, y]);
    }
    let a = inp.node_count;
    inp.node_count += 2;
    inp.segs.push(Seg {
        start,
        count: n + 1,
        cls: 2,
        flags,
        a,
        b: a + 1,
    });
}

/// A ring of four streets (no loose ends) around (0..100, 0..100), start on it.
pub(super) fn base() -> Input {
    let mut inp = Input {
        grades: vec![0.08; 12],
        radii: vec![12.0; 12],
        start: Start {
            x: 50.0,
            z: 0.0,
            rot: 0.0,
            set: true,
        },
        ..Default::default()
    };
    let corners = [[0.0, 0.0], [100.0, 0.0], [100.0, 100.0], [0.0, 100.0]];
    inp.node_count = 4;
    for i in 0..4 {
        let (a, b) = (corners[i], corners[(i + 1) % 4]);
        let start = inp.pts.len();
        inp.pts.push([a[0], a[1], 0.0]);
        inp.pts
            .push([(a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5, 0.0]);
        inp.pts.push([b[0], b[1], 0.0]);
        inp.segs.push(Seg {
            start,
            count: 3,
            cls: 2,
            flags: DRIVABLE,
            a: i,
            b: (i + 1) % 4,
        });
    }
    inp
}

fn kinds(inp: &Input) -> Vec<Kind> {
    check(inp).iter().map(|f| f.kind).collect()
}

fn has(inp: &Input, k: Kind) -> bool {
    kinds(inp).contains(&k)
}

#[test]
fn clean_ring_has_no_findings() {
    assert!(kinds(&base()).is_empty(), "{:?}", kinds(&base()));
}

#[test]
fn loose_end_and_island() {
    let mut inp = base();
    street(&mut inp, 50.0, 50.0, 0.0, 0.0, DRIVABLE);
    let last = inp.segs.len() - 1;
    inp.pts[inp.segs[last].start + 5] = [50.0, 40.0, 0.0];
    for k in 1..5 {
        inp.pts[inp.segs[last].start + k] = [50.0, 8.0 * k as f32, 0.0];
    }
    assert!(has(&inp, Kind::LooseEnd));
    assert!(!has(&inp, Kind::Island));
    let mut far = base();
    street(&mut far, 500.0, 560.0, 500.0, 0.0, DRIVABLE);
    assert!(has(&far, Kind::Island));
}

#[test]
fn steep_street() {
    let mut inp = base();
    assert!(!has(&inp, Kind::Steep));
    inp.pts[1][2] = 10.0;
    assert!(has(&inp, Kind::Steep));
}

#[test]
fn tight_curve() {
    let mut inp = base();
    assert!(!has(&inp, Kind::TightCurve));
    inp.pts[1] = [50.0, 3.0, 0.0];
    inp.pts.splice(1..1, [[45.0, 0.0, 0.0]]);
    inp.pts.splice(3..3, [[55.0, 0.0, 0.0]]);
    let shift = 2;
    inp.segs[0].count += shift;
    for s in inp.segs.iter_mut().skip(1) {
        s.start += shift;
    }
    assert!(has(&inp, Kind::TightCurve), "{:?}", kinds(&inp));
}

fn house(x: f32, z: f32) -> House {
    House {
        x,
        z,
        rot: 0.0,
        hx: 5.0,
        hz: 5.0,
    }
}

#[test]
fn house_without_street() {
    let mut inp = base();
    inp.houses.push(house(50.0, 15.0));
    assert!(!has(&inp, Kind::HouseNoStreet));
    inp.houses.push(house(400.0, 400.0));
    assert!(has(&inp, Kind::HouseNoStreet));
}

fn lake(inp: &mut Input) {
    inp.water = Water {
        ox: 0.0,
        oz: 0.0,
        cell: 10.0,
        cols: 10,
        rows: 10,
        levels: (0..100)
            .map(|i| if i == 55 { 2.0 } else { f32::NAN })
            .collect(),
        ..Default::default()
    };
}

#[test]
fn house_in_water() {
    let mut inp = base();
    lake(&mut inp);
    inp.houses.push(house(20.0, 20.0));
    assert!(!has(&inp, Kind::HouseInWater));
    inp.houses.push(house(55.0, 55.0));
    assert!(has(&inp, Kind::HouseInWater));
}

#[test]
fn street_in_river_without_bridge() {
    let mut inp = base();
    let p = |x: f32| RiverPoint {
        x,
        z: 50.0,
        width: 10.0,
        depth: 2.0,
        level: 1.0,
    };
    inp.water.rivers = vec![vec![p(-50.0), p(150.0)]];
    inp.water.index();
    street(&mut inp, 50.0, 50.0, 0.0, 0.0, DRIVABLE | PROFILE);
    let last = inp.segs.len() - 1;
    for k in 0..6 {
        inp.pts[inp.segs[last].start + k] = [50.0, 20.0 * k as f32, 8.0];
    }
    assert!(!has(&inp, Kind::StreetInWater));
    for k in 0..6 {
        inp.pts[inp.segs[last].start + k][2] = 0.0;
    }
    assert!(has(&inp, Kind::StreetInWater));
}

#[test]
fn start_missing_in_water_in_house() {
    let mut inp = base();
    inp.start = Start::default();
    inp.start.x = 300.0;
    assert!(has(&inp, Kind::NoStart));
    let mut wet = base();
    lake(&mut wet);
    wet.start.x = 55.0;
    wet.start.z = 55.0;
    assert!(has(&wet, Kind::StartInWater));
    let mut inside = base();
    inside.houses.push(house(50.0, 3.0));
    assert!(has(&inside, Kind::StartInHouse));
}

#[test]
fn stop_without_street() {
    let mut inp = base();
    inp.stops.push([50.0, 2.0]);
    assert!(!has(&inp, Kind::StopNoStreet));
    inp.stops.push([50.0, 50.0]);
    assert!(has(&inp, Kind::StopNoStreet));
}

#[test]
fn tunnel_without_exit_and_wet_portal() {
    let mut inp = base();
    inp.tunnels = true;
    inp.water = Water {
        ox: -50.0,
        oz: -50.0,
        cell: 10.0,
        cols: 30,
        rows: 30,
        heights: vec![20.0; 900],
        levels: vec![f32::NAN; 900],
        ..Default::default()
    };
    for p in inp.pts.iter_mut() {
        p[2] = 20.0;
    }
    assert!(!has(&inp, Kind::TunnelNoExit));
    street(&mut inp, 100.0, 200.0, 50.0, 20.0, DRIVABLE);
    let last = inp.segs.len() - 1;
    let s = inp.segs[last];
    for k in 2..6 {
        inp.pts[s.start + k][2] = 5.0;
    }
    // No stored profile: the street follows the ground, whatever its raw heights say.
    assert!(!has(&inp, Kind::TunnelNoExit));
    inp.segs[last].flags |= PROFILE;
    assert!(has(&inp, Kind::TunnelNoExit));
    assert!(!has(&inp, Kind::PortalUnderWater));
    let portal = inp.pts[s.start + 1];
    let c = ((portal[1] + 50.0) / 10.0) as usize * 30 + ((portal[0] + 50.0) / 10.0) as usize;
    inp.water.levels[c] = 25.0;
    assert!(has(&inp, Kind::PortalUnderWater), "{:?}", kinds(&inp));
    inp.tunnels = false;
    assert!(!has(&inp, Kind::TunnelNoExit));
}
