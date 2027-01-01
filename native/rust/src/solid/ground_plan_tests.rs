use super::ground_plan::ground_plan;
use crate::plan_geo::{area, inside};

type Box3 = ([f32; 3], [f32; 3]);

/// Triangles of boxes, given by two corners each.
fn faces(boxes: &[Box3]) -> Vec<[f32; 3]> {
    let mut out = Vec::new();
    for (a, b) in boxes {
        for k in 0..3 {
            let (u, v) = ((k + 1) % 3, (k + 2) % 3);
            for w in [a[k], b[k]] {
                let at = |s: bool, t: bool| {
                    let mut p = [0.0; 3];
                    p[k] = w;
                    p[u] = if s { b[u] } else { a[u] };
                    p[v] = if t { b[v] } else { a[v] };
                    p
                };
                let c = [
                    at(false, false),
                    at(true, false),
                    at(true, true),
                    at(false, true),
                ];
                out.extend([c[0], c[1], c[2], c[0], c[2], c[3]]);
            }
        }
    }
    out
}

fn plan(boxes: &[Box3]) -> Vec<Vec<[f32; 2]>> {
    ground_plan(&faces(boxes), 0.5, 2.0)
}

fn hit(parts: &[Vec<[f32; 2]>], p: [f32; 2]) -> bool {
    parts.iter().any(|part| inside(part, p))
}

fn total(parts: &[Vec<[f32; 2]>]) -> f32 {
    parts.iter().map(|p| area(p).abs()).sum()
}

#[test]
fn a_block_is_its_rectangle() {
    let parts = plan(&[([-20.0, 0.0, -10.0], [20.0, 12.0, 10.0])]);
    assert_eq!(parts.len(), 1);
    assert_eq!(parts[0].len(), 4, "{:?}", parts[0]);
    assert!((total(&parts) - 800.0).abs() < 40.0, "{}", total(&parts));
}

#[test]
fn cables_and_decks_leave_the_ground_free() {
    let parts = plan(&[
        ([-50.0, 0.0, -4.0], [-42.0, 9.0, 4.0]),
        ([42.0, 0.0, -4.0], [50.0, 9.0, 4.0]),
        ([-50.0, 8.0, -1.0], [50.0, 9.0, 1.0]),
    ]);
    assert_eq!(parts.len(), 2);
    assert!(!hit(&parts, [0.0, 0.0]) && hit(&parts, [46.0, 0.0]));
}

#[test]
fn passages_stay_open_and_doors_do_not() {
    // A roof over two blocks, 4 m apart; then the same with a gap of 1 m.
    for (gap, free) in [(4.0, true), (1.0, false)] {
        let parts = plan(&[
            ([-30.0, 0.0, -8.0], [-gap / 2.0, 10.0, 8.0]),
            ([gap / 2.0, 0.0, -8.0], [30.0, 10.0, 8.0]),
            ([-30.0, 3.0, -8.0], [30.0, 10.0, 8.0]),
        ]);
        assert_eq!(!hit(&parts, [0.0, 0.0]), free, "gap of {gap} m");
    }
}

#[test]
fn courts_are_free_and_halls_are_not() {
    let ring = [
        ([-30.0, 0.0, -20.0], [30.0, 10.0, -12.0]),
        ([-30.0, 0.0, 12.0], [30.0, 10.0, 20.0]),
        ([-30.0, 0.0, -20.0], [-22.0, 10.0, 20.0]),
        ([22.0, 0.0, -20.0], [30.0, 10.0, 20.0]),
    ];
    let court = plan(&ring);
    assert!(court.len() > 1, "cut around the court");
    assert!(!hit(&court, [0.0, 0.0]) && hit(&court, [0.3, -16.0]) && hit(&court, [26.0, 0.3]));
    let mut hall = ring.to_vec();
    hall.push(([-30.0, 9.0, -20.0], [30.0, 10.0, 20.0]));
    assert!(hit(&plan(&hall), [0.3, 0.3]));
}

#[test]
fn a_hall_with_a_missing_wall_is_closed_and_a_bridge_is_not() {
    let hall = plan(&[
        ([-30.0, 0.0, -10.0], [30.0, 10.0, -9.0]),
        ([-30.0, 0.0, 9.0], [30.0, 10.0, 10.0]),
        ([29.0, 0.0, -10.0], [30.0, 10.0, 10.0]),
        ([-30.0, 9.0, -10.0], [30.0, 10.0, 10.0]),
    ]);
    assert!(hit(&hall, [0.3, 0.3]));
    let bridge = plan(&[
        ([-60.0, 0.0, -15.0], [-50.0, 10.0, 15.0]),
        ([50.0, 0.0, -15.0], [60.0, 10.0, 15.0]),
        ([-60.0, 9.0, -15.0], [60.0, 10.0, 15.0]),
    ]);
    assert!(!hit(&bridge, [0.3, 0.3]) && hit(&bridge, [55.0, 0.3]));
}

#[test]
fn slanted_walls_are_straight() {
    let mut f = faces(&[([-20.0, 0.0, -6.0], [20.0, 9.0, 6.0])]);
    let (s, c) = 0.4f32.sin_cos();
    for p in &mut f {
        *p = [p[0] * c - p[2] * s, p[1], p[0] * s + p[2] * c];
    }
    let parts = ground_plan(&f, 0.5, 2.0);
    assert_eq!(parts.len(), 1);
    assert!(parts[0].len() <= 10, "{} corners", parts[0].len());
    assert!((total(&parts) - 480.0).abs() < 40.0, "{}", total(&parts));
}
