use super::*;

fn profile() -> Vec<Knot> {
    vec![
        Knot {
            d: 0.0,
            lift: 0.0,
            layer: 1,
        },
        Knot {
            d: 0.0,
            lift: 0.12,
            layer: 1,
        },
        Knot {
            d: 0.3,
            lift: 0.12,
            layer: 2,
        },
        Knot {
            d: 0.3,
            lift: 0.12,
            layer: 2,
        },
    ]
}

fn st(x: f64, z: f64, nx: f64, nz: f64) -> Station {
    Station {
        b: [x, z],
        y: 0.0,
        n: [nx, nz],
        m: 1.0,
        s: 1.0,
        w: 3.0,
        fall: 0.0,
    }
}

#[test]
fn straight_side_has_face_top_and_sidewalk() {
    let chain = [st(0.0, 4.0, 0.0, 1.0), st(10.0, 4.0, 0.0, 1.0)];
    let mut out = Layers::default();
    sweep(&chain, &profile(), &mut out);
    assert_eq!(out.tris[1].len(), 4);
    assert_eq!(out.tris[2].len(), 4);
    // Sidewalk faces up: Godot front face has cross(b-a, c-a).y < 0.
    for t in &out.tris[2] {
        let (a, b, c) = (t[0], t[1], t[2]);
        let y = (b[2] - a[2]) * (c[0] - a[0]) - (b[0] - a[0]) * (c[2] - a[2]);
        assert!(y < 0.0);
    }
}

#[test]
fn tight_inner_corner_folds_into_a_wedge() {
    // Roadway edge turning by 90° around a 1 m arc; the 3.3 m sidewalk must fold.
    let mut chain = vec![st(-10.0, 0.0, 0.0, 1.0)];
    for k in 0..=6 {
        let a = std::f64::consts::FRAC_PI_2 * k as f64 / 6.0;
        // Arc center (0, 1), radius 1, from (0, 0) to (1, 1); outward = towards center.
        let (px, pz) = (a.sin(), 1.0 - a.cos());
        chain.push(st(px, pz, -a.sin(), a.cos()));
    }
    chain.push(st(1.0, 11.0, -1.0, 0.0));
    let pts = offset::offset(&chain, &vec![3.3; chain.len()]);
    // Folded corner: offset lines z = 3.3 and x = 1 - 3.3 meet at (-2.3, 3.3).
    for p in &pts[1..pts.len() - 1] {
        assert!(
            (p[0] + 2.3).abs() < 1e-6 && (p[1] - 3.3).abs() < 1e-6,
            "{p:?}"
        );
    }
    let mut out = Layers::default();
    sweep(&chain, &profile(), &mut out);
    let area: f64 = out.tris[2]
        .iter()
        .map(|t| {
            let (a, b, c) = (t[0], t[1], t[2]);
            0.5 * ((b[0] - a[0]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[0] - a[0])).abs()
        })
        .sum();
    // Sidewalk wedge: L-shaped band, no crossing triangles (area stays below the bound).
    assert!(area > 30.0 && area < 70.0, "{area}");
}

/// Lowest and highest corner of the sidewalk at distance `z` from the roadway axis.
fn heights(out: &Layers, z: f64) -> (f64, f64) {
    out.tris[2]
        .iter()
        .flatten()
        .filter(|p| (p[2] - z).abs() < 1e-6)
        .fold((f64::MAX, f64::MIN), |h, p| (h.0.min(p[1]), h.1.max(p[1])))
}

#[test]
fn only_the_outer_strip_goes_down() {
    let down = |x: f64| Station {
        fall: 0.12,
        ..st(x, 4.0, 0.0, 1.0)
    };
    let mut out = Layers::default();
    sweep(&[down(0.0), down(10.0)], &profile(), &mut out);
    assert_eq!(heights(&out, 4.3), (0.12, 0.12));
    assert_eq!(heights(&out, 6.3), (0.12, 0.12));
    let rim = heights(&out, 7.3);
    assert!(rim.0.abs() < 1e-9 && rim.1.abs() < 1e-9, "{rim:?}");
}

#[test]
fn people_in_the_middle_of_a_narrow_sidewalk_stay_level() {
    let narrow = |x: f64| Station {
        fall: 0.12,
        w: 1.35,
        ..st(x, 4.0, 0.0, 1.0)
    };
    let mut out = Layers::default();
    sweep(&[narrow(0.0), narrow(10.0)], &profile(), &mut out);
    assert_eq!(heights(&out, 4.3 + 1.35 * 0.6), (0.12, 0.12));
}

/// Ground covered by the sidewalk (m²), counted twice where triangles overlap.
fn covered(out: &Layers) -> f64 {
    let area = |t: &[[f64; 3]; 3]| {
        let (a, b, c) = (t[0], t[1], t[2]);
        0.5 * ((b[0] - a[0]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[0] - a[0])).abs()
    };
    out.tris[2].iter().map(area).sum()
}

#[test]
fn the_strip_covers_no_ground_twice_at_a_fold() {
    // Sharp inner corner (60°) where the outer line folds; straight ribs from curb to rim.
    let (sin, cos) = (60.0_f64.to_radians().sin(), 60.0_f64.to_radians().cos());
    let chain = [
        st(-12.0, 0.0, 0.0, 1.0),
        st(-1.0, 0.0, 0.0, 1.0),
        st(-cos, sin, -sin, -cos),
        st(-12.0 * cos, 12.0 * sin, -sin, -cos),
    ];
    let mut out = Layers::default();
    sweep(&chain, &profile(), &mut out);
    let quads: f64 = covered(&out);
    let mut hull = 0.0;
    let (a, b) = (
        offset::offset(&chain, &[0.3; 4]),
        offset::offset(&chain, &[3.3; 4]),
    );
    for i in 0..3 {
        let q = [a[i], a[i + 1], b[i + 1], b[i]];
        let twice: f64 = (0..4)
            .map(|k| q[k][0] * q[(k + 1) % 4][1] - q[(k + 1) % 4][0] * q[k][1])
            .sum();
        hull += 0.5 * twice.abs();
    }
    assert!((quads - hull).abs() < 1e-6, "{quads} {hull}");
}
