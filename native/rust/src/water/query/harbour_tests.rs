//! Harbour basins in the city water ([`super::harbour`]).

use super::city::{City, CityRiver};
use super::harbour::{Harbour, Harbours};
use super::*;

const LEVEL: f32 = -0.2;

/// River along +x, 40 m wide, 3.5 m deep; `depth` m deep basin from its middle to z = 80.
fn port(depth: f32) -> Scene {
    let river = CityRiver {
        pts: vec![(-200.0, 0.0, 10.0), (200.0, 0.0, 9.0)],
        half: 20.0,
        depth: 3.5,
    };
    let outline = vec![(0.0, 0.0), (60.0, 0.0), (60.0, 80.0), (0.0, 80.0)];
    Scene {
        city: City::new(vec![river], vec![], LEVEL, -0.38),
        harbours: Harbours {
            list: vec![Harbour::new(outline, depth)],
            level: LEVEL,
        },
        ..Default::default()
    }
}

#[test]
fn the_quay_is_upright() {
    let sc = port(3.5);
    let wet = sc.sample(30.0, 79.9);
    assert!((wet.depth() - 3.5).abs() < 1e-3, "{wet:?}");
    assert_eq!(wet.flow, (0.0, 0.0));
    let dry = sc.sample(30.0, 80.1);
    assert!(!dry.wet() && dry.bed == 0.0, "{dry:?}");
}

#[test]
fn no_sill_in_the_mouth_and_one_level() {
    let sc = port(3.5);
    for i in 0..=79 {
        let s = sc.sample(30.0, i as f32);
        assert_eq!(s.level, LEVEL);
        assert!((s.depth() - 3.5).abs() < 1e-3, "z = {i}: {s:?}");
    }
    assert!(sc.sample(30.0, 5.0).flow.0 > 0.1, "the river flows on");
}

#[test]
fn a_deeper_berth_dredges_the_river_only_inside() {
    let (sc, mut plain) = (port(4.5), port(4.5));
    plain.harbours = Harbours::default();
    assert!((sc.sample(30.0, 10.0).depth() - 4.5).abs() < 1e-3);
    for x in [-150.0, -1.0, 61.0, 150.0] {
        for z in -25..=25 {
            let z = z as f32;
            assert_eq!(
                format!("{:?}", sc.sample(x, z)),
                format!("{:?}", plain.sample(x, z))
            );
        }
    }
    let shallow = port(1.0).sample(30.0, 2.0);
    assert!(
        (shallow.depth() - 3.5).abs() < 1e-3,
        "a basin never fills the river up"
    );
}

#[test]
fn hills_and_the_world_map_do_not_know_the_basin() {
    let mut sc = port(3.5);
    sc.covered = true;
    assert!(
        !sc.sample(30.0, 60.0).wet(),
        "drawn by the map, not by the world"
    );
    sc.covered = false;
    sc.field = Field {
        heights: vec![4.0; 32 * 32],
        water: vec![0; 32 * 32],
        cols: 32,
        rows: 32,
        ox: -128.0,
        oz: -128.0,
        cell: 8.0,
    };
    assert!(!sc.sample(30.0, 60.0).wet(), "under a hill is land");
}
