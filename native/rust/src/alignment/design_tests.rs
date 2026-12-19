use super::design::{fillet, tangent_arc};
use super::element::{Pose, end};
use super::fit::wrap;
use std::f64::consts::FRAC_PI_2;

fn close(a: f64, b: f64, tol: f64) -> bool {
    (a - b).abs() <= tol
}

#[test]
fn tangent_arc_keeps_heading_and_hits_target() {
    let start = Pose {
        x: 0.0,
        z: 0.0,
        h: 0.0,
    };
    let els = tangent_arc(start, [40.0, 40.0]);
    assert_eq!(els.len(), 1);
    assert!(
        close(els[0].k0, 1.0 / 40.0, 1e-9),
        "quarter circle R 40: {els:?}"
    );
    let e = end(start, &els);
    assert!(close(e.x, 40.0, 1e-6) && close(e.z, 40.0, 1e-6), "{e:?}");
    assert!(close(e.h, FRAC_PI_2, 1e-9));
    assert_eq!(
        tangent_arc(start, [10.0, 0.0])[0].k0,
        0.0,
        "ahead is a straight"
    );
    assert!(
        tangent_arc(start, [-10.0, 0.01]).is_empty(),
        "behind folds back"
    );
}

#[test]
fn fillet_rounds_corner_between_both_straights() {
    let (a, pi, b) = ([0.0, 0.0], [100.0, 0.0], [100.0, 60.0]);
    let (h, r, els) = fillet(a, pi, b, 0.0).expect("corner");
    assert!(close(h, 0.0, 1e-12));
    let e = end(
        Pose {
            x: a[0],
            z: a[1],
            h,
        },
        &els,
    );
    assert!(
        close(e.x, b[0], 0.01) && close(e.z, b[1], 0.01),
        "ends at b: {e:?}"
    );
    assert!(
        close(wrap(e.h - FRAC_PI_2), 0.0, 1e-9),
        "leaves along the second leg"
    );
    assert!(r > 20.0, "uses the short leg: R {r}");
    assert!(els.iter().all(|x| x.turn == 0.0), "tangent everywhere");
    let k_max = els
        .iter()
        .map(|x| x.k0.abs().max(x.k1.abs()))
        .fold(0.0, f64::max);
    assert!(close(k_max, 1.0 / r, 1e-9), "radius is the arc radius");
    let has_spiral = els.iter().any(|x| x.k0 != x.k1);
    assert!(has_spiral, "transition curves: {els:?}");
}

#[test]
fn fillet_radius_limit_and_right_turn() {
    let (a, pi, b) = ([0.0, 0.0], [100.0, 0.0], [160.0, -60.0]);
    let (_, r, els) = fillet(a, pi, b, 15.0).expect("corner");
    assert!(close(r, 15.0, 1e-12));
    assert!(
        els.iter().any(|x| x.k0 < 0.0 || x.k1 < 0.0),
        "right turn is negative"
    );
    let e = end(
        Pose {
            x: 0.0,
            z: 0.0,
            h: 0.0,
        },
        &els,
    );
    assert!(close(e.x, b[0], 0.01) && close(e.z, b[1], 0.01), "{e:?}");
    assert!(
        fillet(a, pi, [0.0, 0.1], 0.0).is_none(),
        "U-turn folds back"
    );
    assert!(fillet(a, a, b, 0.0).is_none(), "empty leg");
}
