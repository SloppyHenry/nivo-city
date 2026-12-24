use super::city::{City, CityLake, CityRiver};
use super::*;

fn city() -> Scene {
    // River along +x, 40 m wide, map heights falling 1 m per 100 m; lake around (0, 500).
    let river = CityRiver {
        pts: vec![(0.0, 0.0, 10.0), (100.0, 0.0, 9.0)],
        half: 20.0,
        depth: 3.5,
    };
    let lake = CityLake::new(
        vec![(-50.0, 450.0), (50.0, 450.0), (50.0, 550.0), (-50.0, 550.0)],
        4.0,
    );
    Scene {
        city: City::new(vec![river], vec![lake], -0.2, -0.38),
        ..Default::default()
    }
}

fn flat_field(h: f32) -> Field {
    Field {
        heights: vec![h; 64 * 64],
        water: vec![0; 64 * 64],
        cols: 64,
        rows: 64,
        ox: -256.0,
        oz: -256.0,
        cell: 8.0,
    }
}

#[test]
fn dry_city_ground_is_flat() {
    let s = city().sample(50.0, 30.0);
    assert!(!s.wet());
    assert_eq!(s.bed, 0.0);
    assert_eq!(s.depth(), 0.0);
}

#[test]
fn city_river_has_a_gentle_shore_and_deep_middle() {
    let sc = city();
    let mid = sc.sample(50.0, 0.0);
    assert_eq!(mid.level, -0.2);
    assert!((mid.bed - (-3.7)).abs() < 1e-3, "{mid:?}");
    assert!((mid.depth() - 3.5).abs() < 1e-3);
    let edge = sc.sample(50.0, 19.9);
    assert!(edge.depth() < 0.3, "{edge:?}");
    // Deeper the further in, never steps.
    let mut last = edge.bed;
    for i in 1..=20 {
        let b = sc.sample(50.0, 19.9 - i as f32).bed;
        assert!(
            b <= last + 1e-4 && last - b < 0.6,
            "step at {i}: {last} -> {b}"
        );
        last = b;
    }
}

#[test]
fn city_river_flows_downhill_fastest_in_the_middle() {
    let sc = city();
    let mid = sc.sample(50.0, 0.0);
    let side = sc.sample(50.0, 15.0);
    assert!(mid.flow.0 > 0.2 && mid.flow.1.abs() < 1e-4, "{mid:?}");
    assert!(side.flow.0 < mid.flow.0);
}

#[test]
fn city_lake_is_still_and_deep_inside() {
    let s = city().sample(0.0, 500.0);
    assert_eq!(s.flow, (0.0, 0.0));
    assert!((s.depth() - 4.0).abs() < 1e-3, "{s:?}");
    assert!(!city().sample(0.0, 560.0).wet());
}

#[test]
fn map_river_level_bed_and_flow() {
    let mut sc = Scene {
        field: flat_field(5.0),
        ..Default::default()
    };
    let r = |x: f32, l: f32| RiverPoint {
        x,
        z: 0.0,
        width: 12.0,
        depth: 2.0,
        level: l,
    };
    sc.set_rivers(vec![vec![r(-100.0, 4.5), r(0.0, 4.0), r(100.0, 3.5)]]);
    let s = sc.sample(0.0, 0.0);
    assert!((s.level - 4.0).abs() < 1e-3);
    assert!((s.bed - 2.0).abs() < 1e-3, "{s:?}");
    assert!(s.flow.0 > 0.35);
    let bank = sc.sample(0.0, 8.0);
    assert!(!bank.wet() && bank.bed <= 5.0 && bank.bed > 4.0, "{bank:?}");
    let far = sc.sample(0.0, 100.0);
    assert!(!far.wet() && far.bed == 5.0);
}

#[test]
fn lake_cells_and_sea() {
    let mut f = flat_field(2.0);
    f.heights[0] = -3.0;
    let mut sc = Scene {
        field: f,
        ..Default::default()
    };
    sc.lake_cells.insert(32 * 64 + 32, 3.0);
    let lake = sc.sample(4.0, 4.0);
    assert_eq!(lake.level, 3.0);
    assert!((lake.depth() - 1.0).abs() < 1e-3);
    let sea = sc.sample(-252.0, -252.0);
    assert_eq!(sea.level, SEA);
}

#[test]
fn basin_and_quay_shape_the_ground() {
    let mut sc = Scene {
        field: flat_field(1.0),
        ..Default::default()
    };
    let pts = vec![(0.0, 0.0), (40.0, 0.0), (40.0, 40.0), (0.0, 40.0)];
    sc.works.push(Work {
        kind: shape::BASIN,
        crest: 1.0,
        level: 0.0,
        depth: 3.0,
        side: 1.0,
        open: vec![false; 4],
        pts,
    });
    let s = sc.sample(20.0, 20.0);
    assert_eq!(s.level, 0.0);
    assert!((s.bed + 3.0).abs() < 1e-3, "{s:?}");
    assert!(!sc.sample(60.0, 20.0).wet());
}

/// A wall next to a river: the dredged strip up to it is water, the land behind it is not, and
/// an ordinary bank stays dry right from the edge.
#[test]
fn water_reaches_up_to_a_wall_beside_the_river() {
    let mut sc = Scene {
        field: flat_field(1.0),
        ..Default::default()
    };
    let r = |z: f32| RiverPoint {
        x: 0.0,
        z,
        width: 24.0,
        depth: 2.0,
        level: 0.5,
    };
    sc.set_rivers(vec![vec![r(-200.0), r(200.0)]]);
    sc.works.push(Work {
        kind: shape::WALL,
        crest: 2.0,
        level: 0.5,
        depth: 2.5,
        side: -1.0,
        open: vec![false; 2],
        pts: vec![(14.0, -40.0), (14.0, 40.0)],
    });
    let strip = sc.sample(13.0, 0.0);
    assert_eq!(strip.level, 0.5);
    assert!((strip.depth() - 2.5).abs() < 1e-3, "{strip:?}");
    assert!(!sc.sample(14.5, 0.0).wet(), "land behind the wall");
    assert!(!sc.sample(12.5, 120.0).wet(), "bank without a wall");
}

#[test]
fn lake_sheet_counts_where_the_ground_next_to_it_is_lower() {
    let mut f = flat_field(2.0);
    f.heights[32 * 64 + 33] = 0.0;
    let mut sc = Scene {
        field: f,
        ..Default::default()
    };
    sc.lake_cells.insert(32 * 64 + 32, 1.5);
    assert_eq!(sc.sample(12.0, 4.0).level, 1.5, "dip beside the lake cell");
    assert!(!sc.sample(4.0, 14.0).wet(), "higher ground beside it");
}

/// Below a dam the river keeps its own level, and the dry foot of the dam stays dry, although
/// the lake behind it lies higher and in the next cell.
#[test]
fn dam_lake_does_not_reach_below_the_dam() {
    let mut sc = Scene {
        field: flat_field(1.0),
        ..Default::default()
    };
    let r = |z: f32| RiverPoint {
        x: 0.0,
        z,
        width: 10.0,
        depth: 1.0,
        level: 0.5,
    };
    sc.set_rivers(vec![vec![r(-200.0), r(200.0)]]);
    for i in 24..40 {
        sc.lake_cells.insert(32 * 64 + i, 8.0); // z 0 … 8, lake in the south of the dam
    }
    sc.works.push(Work {
        kind: shape::DAM,
        crest: 10.0,
        level: 8.0,
        depth: 0.0,
        side: 1.0,
        open: vec![false; 2],
        pts: vec![(-60.0, -1.0), (60.0, -1.0)],
    });
    assert_eq!(sc.sample(0.0, 4.0).level, 8.0, "in the lake");
    assert!(
        (sc.sample(0.0, -4.0).level - 0.5).abs() < 1e-3,
        "river below"
    );
    assert!(!sc.sample(30.0, -4.0).wet(), "foot of the dam beside it");
}

#[test]
fn a_higher_river_nearby_does_not_lift_a_lower_one() {
    let mut sc = Scene {
        field: flat_field(1.0),
        ..Default::default()
    };
    let r = |x: f32, z: f32, width: f32, level: f32| RiverPoint {
        x,
        z,
        width,
        depth: 2.0,
        level,
    };
    let high = vec![r(0.0, -100.0, 40.0, 3.0), r(0.0, 100.0, 40.0, 3.0)];
    let low = vec![r(28.0, -100.0, 10.0, 0.0), r(28.0, 100.0, 10.0, 0.0)];
    sc.set_rivers(vec![high, low]);
    assert_eq!(sc.sample(26.0, 0.0).level, 0.0, "inside the lower river");
    assert_eq!(sc.sample(10.0, 0.0).level, 3.0, "inside the higher river");
}

#[test]
fn many_lookups_are_fast() {
    let sc = city();
    let t = std::time::Instant::now();
    let mut acc = 0.0;
    for i in 0..10_000 {
        acc += sc.sample(i as f32 * 0.01, (i % 50) as f32).bed;
    }
    assert!(acc.is_finite());
    assert!(t.elapsed().as_millis() < 200, "{:?}", t.elapsed());
}

#[test]
fn grow_widens_the_mask_by_one_cell() {
    let mut m = vec![0u8; 25];
    m[12] = 1;
    let g = grow(&m, 5, 5);
    assert_eq!(g.iter().filter(|v| **v == 1).count(), 9);
    assert_eq!(g[0], 0);
}

#[test]
fn tiles_mark_where_any_cell_is_set() {
    let mut m = vec![0u8; 6 * 4];
    m[6 + 4] = 1;
    let t = super::tiles(&m, 6, 4, 3);
    assert_eq!(t, vec![0, 1, 0, 0]);
}

/// City water below the hills of a map is land; at ground height 0 it is water as ever.
#[test]
fn city_water_below_the_ground_is_land() {
    let mut sc = city();
    let open = sc.sample(50.0, 0.0);
    sc.field = flat_field(0.0);
    assert_eq!(
        sc.sample(50.0, 0.0),
        open,
        "ground 0 is drawn below the level"
    );
    sc.field = flat_field(0.04);
    assert!(sc.sample(50.0, 0.0).wet(), "just below the surface");
    sc.field = flat_field(0.06);
    assert!(!sc.sample(50.0, 0.0).wet(), "just above it");
    sc.field = flat_field(8.0);
    let hill = sc.sample(50.0, 0.0);
    assert!(
        !hill.wet() && hill.bed == 8.0 && hill.flow == (0.0, 0.0),
        "{hill:?}"
    );
    sc.covered = true;
    assert_eq!(
        sc.sample(50.0, 0.0),
        open,
        "for the bed of the city water itself"
    );
}

/// Water of the map on such a hill is not swallowed by the city river below.
#[test]
fn map_water_above_the_covered_city_river() {
    let mut sc = city();
    sc.field = flat_field(8.0);
    let r = |x: f32| RiverPoint {
        x,
        z: 0.0,
        width: 12.0,
        depth: 2.0,
        level: 7.5,
    };
    sc.set_rivers(vec![vec![r(-100.0), r(200.0)]]);
    let s = sc.sample(50.0, 0.0);
    assert!((s.level - 7.5).abs() < 1e-3 && s.depth() > 1.5, "{s:?}");
}
