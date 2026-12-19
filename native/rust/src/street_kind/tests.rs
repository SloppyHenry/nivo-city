use super::classify::*;
use super::cross;
use super::piers;
use crate::street_profile::field::{Field, WATER_CLEAR, Water};
use crate::street_profile::line::{self, LineSpec};
use crate::water::river::RiverPoint;

fn s(s: f32, road: f32, ground: f32) -> Sample {
    Sample {
        s,
        road,
        ground,
        water: None,
    }
}

/// Line of 100 m with the road `dy(s)` above flat ground.
fn line_with(dy: impl Fn(f32) -> f32, forced: u8) -> Vec<(f32, f32, u8)> {
    let v: Vec<Sample> = (0..=50)
        .map(|i| s(i as f32 * 2.0, dy(i as f32 * 2.0), 0.0))
        .collect();
    classify(&v, forced)
}

#[test]
fn flat_street_is_ground() {
    assert_eq!(line_with(|_| 0.0, 0), vec![(0.0, 100.0, GROUND)]);
}

#[test]
fn high_middle_is_bridge_with_embankment_ramps() {
    let r = line_with(|x| (8.0 - (x - 50.0).abs() * 0.2).max(0.0), 0);
    let kinds: Vec<u8> = r.iter().map(|k| k.2).collect();
    assert_eq!(kinds, vec![GROUND, EMBANK, BRIDGE, EMBANK, GROUND]);
    let b = r[2];
    assert!(b.0 > 20.0 && b.1 < 80.0, "{b:?}");
}

#[test]
fn deep_middle_is_tunnel() {
    let r = line_with(|x| -(12.0 - (x - 50.0).abs() * 0.3).max(0.0), 0);
    assert!(r.iter().any(|k| k.2 == TUNNEL), "{r:?}");
    assert!(!r.iter().any(|k| k.2 == BRIDGE));
}

#[test]
fn forced_bridge_takes_over_low_embankment() {
    let r = line_with(
        |x| if (30.0..70.0).contains(&x) { 2.0 } else { 0.0 },
        BRIDGE,
    );
    assert!(r.iter().any(|k| k.2 == BRIDGE && k.1 - k.0 > 30.0), "{r:?}");
    let auto = line_with(|x| if (30.0..70.0).contains(&x) { 2.0 } else { 0.0 }, 0);
    assert!(!auto.iter().any(|k| k.2 == BRIDGE));
}

#[test]
fn short_bridge_stays_embankment_and_gaps_close() {
    let r = line_with(|x| if (40.0..45.0).contains(&x) { 5.0 } else { 0.0 }, 0);
    assert!(!r.iter().any(|k| k.2 == BRIDGE), "{r:?}");
    let g = line_with(
        |x| {
            if (20.0..80.0).contains(&x) && !(48.0..52.0).contains(&x) {
                5.0
            } else {
                0.0
            }
        },
        0,
    );
    assert_eq!(g.iter().filter(|k| k.2 == BRIDGE).count(), 1, "{g:?}");
}

#[test]
fn water_is_always_bridge() {
    let mut v: Vec<Sample> = (0..=20).map(|i| s(i as f32 * 2.0, 1.0, 0.8)).collect();
    v[10].water = Some(0.0);
    v[11].water = Some(0.0);
    let r = classify(&v, 0);
    assert!(r.iter().any(|k| k.2 == BRIDGE), "{r:?}");
}

#[test]
fn piers_avoid_blocked_places() {
    let step = 2.0;
    let blocked: Vec<bool> = (0..=50)
        .map(|i| (20.0..40.0).contains(&(i as f32 * step)))
        .collect();
    let p = piers::place(100.0, step, &blocked);
    assert!(!p.is_empty());
    for x in &p {
        assert!(!(20.0..40.0).contains(x), "{p:?}");
    }
    let free = piers::place(100.0, step, &[]);
    assert_eq!(free.len(), 3, "{free:?}");
}

#[test]
fn piers_into_water_only_when_span_too_long() {
    let step = 2.0;
    let all: Vec<bool> = vec![true; 101];
    assert!(piers::place(60.0, step, &all).is_empty());
    assert!(!piers::place(200.0, step, &all).is_empty());
}

#[test]
fn crossing_gap_is_measured() {
    let a = [[0.0, 10.0, 50.0], [100.0, 10.0, 50.0]];
    let b = vec![vec![[50.0, 2.0, 0.0], [50.0, 2.0, 100.0]]];
    let c = cross::crossings(&a, &b);
    assert_eq!(c.len(), 1);
    assert!((c[0].s - 50.0).abs() < 1e-3);
    assert!((c[0].y_new - c[0].y_other - 8.0).abs() < 1e-3);
}

#[test]
fn street_over_river_gets_clearance() {
    let h = vec![10.0f32; 64 * 64];
    let river = vec![
        RiverPoint {
            x: 256.0,
            z: 0.0,
            width: 20.0,
            depth: 2.0,
            level: 8.0,
        },
        RiverPoint {
            x: 256.0,
            z: 512.0,
            width: 20.0,
            depth: 2.0,
            level: 8.0,
        },
    ];
    let water = Water::new(Vec::new(), vec![river]);
    let field = Field {
        heights: &h,
        cols: 64,
        rows: 64,
        origin: [0.0, 0.0],
        cell: 8.0,
        water: Some(&water),
    };
    let pts = [[100.0, 256.0], [412.0, 256.0]];
    let spec = LineSpec {
        pts: &pts,
        ya: 10.0,
        yb: 10.0,
        limit: 0.06,
        flat_a: 0.0,
        flat_b: 0.0,
        round: 14.0,
    };
    let prof = line::profile(&field, &spec);
    let mid = prof
        .iter()
        .filter(|p| (p[0] - 256.0).abs() < 10.0)
        .map(|p| p[1])
        .fold(f32::INFINITY, f32::min);
    assert!(mid >= 8.0 + WATER_CLEAR - 1e-3, "{mid} {prof:?}");
    let full: Vec<[f32; 3]> = prof.clone();
    let runs = classify(&super::samples(&field, &full), 0);
    let br = runs.iter().find(|r| r.2 == BRIDGE).expect("bridge");
    assert!(br.0 < 156.0 - 10.0 && br.1 > 156.0 + 10.0, "{runs:?}");
}

#[test]
fn crossing_on_a_vertex_counts_once_and_ends_do_not() {
    let a = [[0.0, 10.0, 50.0], [50.0, 10.0, 50.0], [100.0, 10.0, 50.0]];
    let b = vec![vec![[50.0, 2.0, 0.0], [50.0, 2.0, 100.0]]];
    assert_eq!(cross::crossings(&a, &b).len(), 1);
    let t = vec![vec![[0.0, 2.0, 0.0], [0.0, 2.0, 100.0]]];
    assert!(
        cross::crossings(&a, &t).is_empty(),
        "end on the other street"
    );
}

#[test]
fn short_street_over_water_keeps_its_grade() {
    let h = vec![0.0f32; 64 * 64];
    let water = Water::new(vec![-0.4; 64 * 64], Vec::new());
    let field = Field {
        heights: &h,
        cols: 64,
        rows: 64,
        origin: [0.0, 0.0],
        cell: 8.0,
        water: Some(&water),
    };
    let pts = [[100.0, 100.0], [130.0, 100.0]];
    let spec = LineSpec {
        pts: &pts,
        ya: 0.0,
        yb: 0.0,
        limit: 0.08,
        flat_a: 0.0,
        flat_b: 0.0,
        round: 14.0,
    };
    let prof = line::profile(&field, &spec);
    for w in prof.windows(2) {
        let run = ((w[1][0] - w[0][0]).powi(2) + (w[1][2] - w[0][2]).powi(2)).sqrt();
        assert!((w[1][1] - w[0][1]).abs() <= 0.08 * run + 1e-3, "{prof:?}");
    }
}

#[test]
fn low_street_over_water_is_reported() {
    let mut v: Vec<Sample> = (0..=10).map(|i| s(i as f32 * 2.0, 1.0, 0.0)).collect();
    assert!(super::lowest_over_water(&v).is_none());
    v[5].water = Some(-0.4);
    let (st, miss) = super::lowest_over_water(&v).expect("too low");
    assert!((st - 10.0).abs() < 1e-3 && (miss - (WATER_CLEAR - 1.4)).abs() < 1e-3);
    v[5].road = 5.0;
    assert!(super::lowest_over_water(&v).is_none());
    v[5].road = 4.4;
    assert!(
        super::lowest_over_water(&v).is_none(),
        "chord sag stays valid"
    );
}
