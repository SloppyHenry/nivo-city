//! Area rules: start in a no-go area, zone without a street, overlapping zones.

use super::areas::{contains, overlap};
use super::check;
use super::input::Kind;
use super::tests::base;

fn square(x: f32, z: f32, s: f32) -> Vec<[f32; 2]> {
    vec![[x, z], [x + s, z], [x + s, z + s], [x, z + s]]
}

fn has(inp: &super::input::Input, k: Kind) -> bool {
    check(inp).iter().any(|f| f.kind == k)
}

#[test]
fn polygon_helpers() {
    let a = square(0.0, 0.0, 10.0);
    assert!(contains(&a, [5.0, 5.0]));
    assert!(!contains(&a, [15.0, 5.0]));
    assert!(overlap(&a, &square(5.0, 5.0, 10.0)).is_some());
    assert!(
        overlap(&a, &square(2.0, 2.0, 3.0)).is_some(),
        "inside counts"
    );
    assert!(
        overlap(&a, &square(10.0, 0.0, 10.0)).is_none(),
        "touching edges only"
    );
}

#[test]
fn start_in_no_go_area() {
    let mut inp = base();
    inp.starts = vec![[50.0, 0.0], [300.0, 300.0]];
    assert!(!has(&inp, Kind::StartBlocked));
    inp.blocked = vec![square(290.0, 290.0, 20.0)];
    let n = check(&inp)
        .iter()
        .filter(|f| f.kind == Kind::StartBlocked)
        .count();
    assert_eq!(n, 1);
}

#[test]
fn zone_without_street() {
    let mut inp = base();
    inp.zones = vec![square(10.0, 10.0, 80.0)];
    assert!(!has(&inp, Kind::ZoneNoStreet), "ring street within reach");
    inp.zones = vec![square(400.0, 400.0, 50.0)];
    assert!(has(&inp, Kind::ZoneNoStreet));
    inp.zones = vec![square(-50.0, -50.0, 200.0)];
    assert!(!has(&inp, Kind::ZoneNoStreet), "streets inside the zone");
}

#[test]
fn overlapping_zones() {
    let mut inp = base();
    inp.zones = vec![square(0.0, 0.0, 50.0), square(50.0, 0.0, 50.0)];
    assert!(!has(&inp, Kind::ZonesOverlap));
    inp.zones.push(square(40.0, 40.0, 20.0));
    let n = check(&inp)
        .iter()
        .filter(|f| f.kind == Kind::ZonesOverlap)
        .count();
    assert_eq!(n, 2);
}
