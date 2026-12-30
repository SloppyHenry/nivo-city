use super::fill::{area, triangles};
use super::houses;
use super::names::straights;
use super::shore::distance;
use super::strokes::{Mesh, Pen, dashes};
use crate::plan_geo::P;

fn pen(half: f32, min_px: f32) -> Pen {
    Pen {
        half,
        min_px,
        from_ppm: 0.0,
        color: [1.0; 4],
    }
}

fn covered(ring: &[P]) -> f32 {
    triangles(ring)
        .chunks(3)
        .map(|t| area(&[ring[t[0]], ring[t[1]], ring[t[2]]]).abs())
        .sum()
}

#[test]
fn triangles_cover_a_hollow_shape_in_both_windings() {
    let mut l = vec![
        [0.0, 0.0],
        [4.0, 0.0],
        [4.0, 1.0],
        [1.0, 1.0],
        [1.0, 4.0],
        [0.0, 4.0],
    ];
    assert!((covered(&l) - 7.0).abs() < 1e-4);
    l.reverse();
    assert!((covered(&l) - 7.0).abs() < 1e-4);
    assert!(triangles(&l[..2]).is_empty());
}

#[test]
fn crossing_outlines_end() {
    let bow = [[0.0, 0.0], [2.0, 2.0], [2.0, 0.0], [0.0, 2.0], [1.0, 5.0]];
    assert_eq!(triangles(&bow).len(), 9);
}

#[test]
fn a_line_is_as_wide_as_its_pen_and_knows_its_least_width() {
    let mut m = Mesh::default();
    m.line(&[[0.0, 0.0], [10.0, 0.0]], &pen(4.0, 2.0), false);
    assert_eq!(m.points.len(), 4);
    assert!(m.edge.iter().all(|e| (e[1].abs() - 4.0).abs() < 1e-4));
    // Half of 2 px over 4 m: at 0.1 px/m the edge moves out to 1 px.
    assert!((m.scale[0] / 0.1 * 4.0 * 0.1 - 1.0).abs() < 1e-4);
    assert!(m.index.iter().all(|i| (*i as usize) < m.points.len()));
}

#[test]
fn sharp_bends_stay_near_the_line() {
    let mut m = Mesh::default();
    m.line(&[[0.0, 0.0], [10.0, 0.0], [0.0, 1.0]], &pen(2.0, 0.0), true);
    assert!(m.edge.iter().all(|e| e[0].hypot(e[1]) < 2.0 * 1.2));
    m.line(&[[1.0, 1.0], [1.0, 1.0]], &pen(2.0, 0.0), true);
    m.line(&[], &pen(2.0, 0.0), true);
}

#[test]
fn dashes_leave_gaps_as_long() {
    let parts = dashes(&[[0.0, 0.0], [6.0, 0.0], [6.0, 4.0]], 2.0);
    assert_eq!(parts.len(), 3);
    assert_eq!(parts[1], vec![[4.0, 0.0], [6.0, 0.0]]);
    assert_eq!(dashes(&[[0.0, 0.0], [6.0, 0.0]], 0.0).len(), 1);
}

#[test]
fn shore_is_the_middle_of_the_range() {
    // Left half water, 4 m cells.
    let mask: Vec<u8> = (0..20 * 10).map(|i| u8::from(i % 20 < 10)).collect();
    let d = distance(&mask, 20, 10, 4.0, 40.0);
    let row = &d[100..120];
    assert!(row[0] > 200 && row[19] < 56, "{row:?}");
    assert!(row[9] > 128 && row[10] < 128, "{row:?}");
    assert!(row.windows(2).all(|w| w[0] >= w[1]));
    assert!(distance(&mask, 3, 3, 4.0, 40.0).is_empty());
    let dry = distance(&[0; 100], 10, 10, 4.0, 40.0);
    assert!(dry.iter().all(|v| *v <= 1));
}

#[test]
fn names_go_along_straight_stretches() {
    let bend = vec![
        [0.0, 0.0],
        [50.0, 0.0],
        [100.0, 2.0],
        [100.0, 90.0],
        [105.0, 90.0],
    ];
    let s = straights(&[vec![], bend], 40.0);
    assert_eq!(s.len(), 10);
    assert_eq!(s[..5], [1.0, 0.0, 0.0, 100.0, 2.0]);
    assert_eq!(s[8], 100.0);
}

#[test]
fn roofs_never_reach_a_street() {
    let mut streets = houses::Streets::default();
    streets.add(&[[-100.0, 0.0], [100.0, 0.0]], 5.0);
    let ring = vec![[0.0, 8.0], [20.0, 8.0], [20.0, 38.0], [0.0, 38.0]];
    for high in [4.0, 30.0, 150.0] {
        let (up, squeeze, south) = houses::fit(&ring, high, &streets);
        let roof = 8.0 + (south - 8.0) * squeeze - up;
        assert!(up > 1.0 && roof >= 4.9, "{high}: {up} {squeeze} {roof}");
        assert!(squeeze <= 0.56);
    }
    let open = houses::fit(&ring, 150.0, &houses::Streets::default());
    assert!((open.0 - houses::rise(150.0)).abs() < 1e-3 && open.1 == 0.0);
}

#[test]
fn flat_houses_have_no_shift_and_grown_ones_have_windows() {
    let house = || houses::House {
        ring: vec![[0.0, 0.0], [20.0, 0.0], [20.0, 20.0], [0.0, 20.0]],
        high: 60.0,
        color: [0.5, 0.4, 0.3, 1.0],
    };
    let mut flat = Mesh::default();
    let mut grown = Mesh::default();
    let none = houses::Streets::default();
    let mut look = houses::Look {
        rim: [1.0; 4],
        rim_from: 0.9,
        relief: false,
    };
    houses::all(&mut flat, vec![house()], &none, &look);
    look.relief = true;
    houses::all(&mut grown, vec![house()], &none, &look);
    assert!(flat.scale.chunks(4).all(|c| c[2] == 0.0 && c[3] == 0.0));
    assert!(grown.scale.chunks(4).any(|c| c[2] < -10.0));
    assert!(grown.scale.chunks(4).any(|c| c[3] == 1.0));
    assert!(grown.scale.chunks(4).all(|c| c[2] <= 0.0));
}

#[test]
fn a_sign_at_a_corner_names_the_street_along_its_plate() {
    let lines = vec![
        vec![[-100.0, 0.0], [0.0, 0.0], [100.0, 0.0]],
        vec![[0.0, -100.0], [0.0, 100.0]],
        vec![[0.0, 300.0], [100.0, 300.0]],
    ];
    let signs = [
        [12.0, 6.0, 1.0, 0.0],
        [8.0, 11.0, 0.0, -1.0],
        [50.0, 200.0, 1.0, 0.0],
    ];
    assert_eq!(super::signs::beside(&lines, &signs), [0, 1, -1]);
}
