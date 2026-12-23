use super::rules::*;
use crate::plan_geo::{P, footprint};

const RECT: [f32; 4] = [-5.0, -4.0, 10.0, 8.0];

fn band(a: P, b: P, half: f32) -> Band {
    Band { a, b, half }
}

fn close(a: P, b: P) -> bool {
    (a[0] - b[0]).abs() < 0.01 && (a[1] - b[1]).abs() < 0.01
}

#[test]
fn front_edge_on_the_sidewalk_edge() {
    let road = [band([0.0, 0.0], [100.0, 0.0], 10.0)];
    let s = snap([33.3, 25.0], RECT, &road);
    assert!(s.snapped && close(s.pos, [33.0, 14.1]), "{s:?}");
    assert!(close(snap([50.0, -30.0], RECT, &road).pos, [50.0, -14.1]));
    assert!(!collides(&footprint(s.pos, s.rot, RECT), &road));
    assert!(!snap([50.0, 500.0], RECT, &road).snapped);
}

#[test]
fn corner_house_lines_up_with_the_cross_street() {
    let roads = [
        band([0.0, 0.0], [100.0, 0.0], 10.0),
        band([60.0, -50.0], [60.0, 50.0], 8.0),
    ];
    let s = snap_free([48.0, 20.0], RECT, &roads, &[], 0.0);
    assert!(s.free && s.corner && close(s.pos, [47.9, 15.1]), "{s:?}");
    assert!(!snap_free([36.0, 20.0], RECT, &roads, &[], 0.0).corner);
}

#[test]
fn taken_spot_slides_along_the_street() {
    let road = [band([0.0, 0.0], [100.0, 0.0], 10.0)];
    let taken = vec![vec![[45.0, 9.0], [55.0, 9.0], [55.0, 19.0], [45.0, 19.0]]];
    let s = snap_free([50.0, 25.0], RECT, &road, &taken, 0.0);
    assert!(s.free && close(s.pos, [60.0, 14.1]), "{s:?}");
}

#[test]
fn overlap_needs_a_quarter_square_metre() {
    let a = footprint([0.0, 0.0], 0.0, RECT);
    let near = footprint([9.99, 0.0], 0.0, RECT);
    let over = footprint([9.9, 0.0], 0.0, RECT);
    let inside = footprint([0.0, 0.0], 45.0, [-1.0, -1.0, 2.0, 2.0]);
    assert!(!overlaps(&a, &near) && overlaps(&a, &over));
    assert!(overlaps(&a, &inside) && overlaps(&inside, &a));
}

#[test]
fn a_stand_moves_to_the_nearest_free_place() {
    let road = [band([0.0, 0.0], [100.0, 0.0], 10.0)];
    let house = vec![vec![[40.0, 10.0], [60.0, 10.0], [60.0, 30.0], [40.0, 30.0]]];
    let stand = [-2.0, -2.0, 4.0, 4.0];
    let free = [50.0, 60.0];
    assert_eq!(free_spot(free, 0.0, stand, &road, &house, 20.0), Some(free));
    for taken in [[50.0, 20.0], [20.0, 3.0]] {
        let p = free_spot(taken, 30.0, stand, &road, &house, 20.0).unwrap();
        assert!(is_free(&footprint(p, 30.0, stand), &road, &house));
    }
    assert_eq!(
        free_spot([50.0, 20.0], 0.0, stand, &road, &house, 3.0),
        None
    );
}
