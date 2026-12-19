use super::element::{Element, Pose, end, length, sample};
use super::fit::{densify, fit};

const TOL: f64 = 0.05;

fn origin() -> Pose {
    Pose {
        x: 0.0,
        z: 0.0,
        h: 0.0,
    }
}

fn dist_seg(p: [f64; 2], a: [f64; 2], b: [f64; 2]) -> f64 {
    let (dx, dz) = (b[0] - a[0], b[1] - a[1]);
    let l2 = dx * dx + dz * dz;
    let u = if l2 > 0.0 {
        (((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l2).clamp(0.0, 1.0)
    } else {
        0.0
    };
    ((p[0] - a[0] - dx * u).powi(2) + (p[1] - a[1] - dz * u).powi(2)).sqrt()
}

fn dist_poly(p: [f64; 2], poly: &[[f64; 2]]) -> f64 {
    poly.windows(2)
        .map(|w| dist_seg(p, w[0], w[1]))
        .fold(f64::INFINITY, f64::min)
}

/// Largest distance both ways between the fitted alignment and the polyline.
fn deviation(poly: &[[f64; 2]], tol: f64) -> (f64, usize) {
    let (start, els) = fit(poly, tol);
    let curve: Vec<[f64; 2]> = sample(start, &els, 0.25)
        .iter()
        .map(|p| [p.x, p.z])
        .collect();
    let a = curve
        .iter()
        .map(|&p| dist_poly(p, poly))
        .fold(0.0, f64::max);
    let b = densify(poly)
        .iter()
        .map(|&p| dist_poly(p, &curve))
        .fold(0.0, f64::max);
    (a.max(b), els.len())
}

#[test]
fn arc_closed_form_quarter_circle() {
    let r = 20.0;
    let e = Element::arc(r * std::f64::consts::FRAC_PI_2, 1.0 / r);
    let p = e.at(origin(), e.len);
    assert!((p.x - r).abs() < 1e-9 && (p.z - r).abs() < 1e-9);
    assert!((p.h - std::f64::consts::FRAC_PI_2).abs() < 1e-12);
}

#[test]
fn spiral_matches_arc_when_curvature_constant_and_turns_by_mean() {
    let s = Element::spiral(30.0, 0.0, 0.02);
    let p = s.at(origin(), 30.0);
    assert!(
        (p.h - 0.3).abs() < 1e-12,
        "heading = mean curvature × length"
    );
    // Clothoid end offset ≈ L²/(6R) for small angles.
    assert!((p.z - 30.0 * 30.0 * 0.02 / 6.0).abs() < 0.05, "z = {}", p.z);
    let a = Element::spiral(10.0, 0.05, 0.05).at(origin(), 10.0);
    let b = Element::arc(10.0, 0.05).at(origin(), 10.0);
    assert!((a.x - b.x).abs() < 1e-9 && (a.z - b.z).abs() < 1e-9);
}

#[test]
fn sample_includes_joints_and_ends_at_end() {
    let els = [
        Element::line(10.0),
        Element::spiral(10.0, 0.0, 0.05),
        Element::arc(5.0, 0.05),
    ];
    let pts = sample(origin(), &els, 3.0);
    let e = end(origin(), &els);
    let last = pts.last().unwrap();
    assert!((last.x - e.x).abs() < 1e-9 && (last.z - e.z).abs() < 1e-9);
    assert!(
        pts.iter()
            .any(|p| (p.x - 10.0).abs() < 1e-9 && p.z.abs() < 1e-9)
    );
    assert!((length(&els) - 25.0).abs() < 1e-12);
}

#[test]
fn straight_polyline_is_one_line() {
    let poly = [[0.0, 0.0], [40.0, 0.0], [100.0, 0.0]];
    let (_, els) = fit(&poly, TOL);
    assert_eq!(els.len(), 1);
    assert!((els[0].len - 100.0).abs() < 1e-9);
}

#[test]
fn sampled_arc_fits_one_arc() {
    let r = 30.0;
    let poly: Vec<[f64; 2]> = (0..=24)
        .map(|i| {
            let a = i as f64 / 24.0 * std::f64::consts::FRAC_PI_2;
            [r * a.sin(), r - r * a.cos()]
        })
        .collect();
    let (dev, n) = deviation(&poly, TOL);
    assert!(dev < 1.5 * TOL, "dev {dev}");
    assert!(n <= 3, "elements {n}");
}

#[test]
fn line_arc_line_stays_within_tolerance_and_tangent() {
    let mut poly = vec![[-50.0, 0.0]];
    let r = 25.0;
    for i in 0..=16 {
        let a = i as f64 / 16.0 * std::f64::consts::FRAC_PI_2;
        poly.push([r * a.sin(), r - r * a.cos()]);
    }
    poly.push([r, r + 60.0]);
    let (dev, _) = deviation(&poly, TOL);
    assert!(dev < 1.5 * TOL, "dev {dev}");
    let (_, els) = fit(&poly, TOL);
    assert!(
        els.iter().all(|e| e.turn.abs() < 1e-9),
        "no kinks on a smooth line"
    );
}

#[test]
fn sharp_kink_stays_a_kink() {
    let poly = [[0.0, 0.0], [30.0, 0.0], [30.0, 30.0]];
    let (_, els) = fit(&poly, TOL);
    let turns: f64 = els.iter().map(|e| e.turn.abs()).sum();
    assert!(turns > 1.0, "the 90° corner is kept: {els:?}");
    let (dev, _) = deviation(&poly, TOL);
    assert!(dev < 0.1, "dev {dev}");
}

#[test]
fn f32_rounded_arc_is_one_arc() {
    let r = 40.0;
    let poly: Vec<[f64; 2]> = (0..25)
        .map(|i| {
            let a = i as f64 / 24.0 * std::f64::consts::FRAC_PI_2;
            [(r * a.sin()) as f32 as f64, (r - r * a.cos()) as f32 as f64]
        })
        .collect();
    let (_, els) = fit(&poly, 0.05);
    assert!(els.len() <= 3, "one arc expected: {els:?}");
}
