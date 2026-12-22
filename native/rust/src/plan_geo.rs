//! Small 2D helpers in the xz plane (meters), shared with the map server (`native/map_mcp`).

pub type P = [f32; 2];

pub fn dist(a: P, b: P) -> f32 {
    (a[0] - b[0]).hypot(a[1] - b[1])
}

pub fn lerp(a: P, b: P, t: f32) -> P {
    [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]
}

/// Closest point on segment a-b to p and its parameter t.
pub fn closest(p: P, a: P, b: P) -> (P, f32) {
    let (dx, dz) = (b[0] - a[0], b[1] - a[1]);
    let l2 = dx * dx + dz * dz;
    if l2 < 1e-9 {
        return (a, 0.0);
    }
    let t = (((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l2).clamp(0.0, 1.0);
    (lerp(a, b, t), t)
}

/// Proper crossing of a-b with c-d: (t on a-b, u on c-d), both strictly inside (0, 1).
pub fn cross(a: P, b: P, c: P, d: P) -> Option<(f32, f32)> {
    let r = [b[0] - a[0], b[1] - a[1]];
    let s = [d[0] - c[0], d[1] - c[1]];
    let den = r[0] * s[1] - r[1] * s[0];
    if den.abs() < 1e-9 {
        return None;
    }
    let q = [c[0] - a[0], c[1] - a[1]];
    let t = (q[0] * s[1] - q[1] * s[0]) / den;
    let u = (q[0] * r[1] - q[1] * r[0]) / den;
    let eps = 1e-4;
    (t > eps && t < 1.0 - eps && u > eps && u < 1.0 - eps).then_some((t, u))
}

pub fn length(line: &[P]) -> f32 {
    line.windows(2).map(|w| dist(w[0], w[1])).sum()
}

/// Point at distance `s` along the polyline, with the unit direction there.
pub fn at(line: &[P], s: f32) -> (P, P) {
    let mut left = s.max(0.0);
    for w in line.windows(2) {
        let l = dist(w[0], w[1]);
        if left <= l && l > 1e-6 {
            let d = [(w[1][0] - w[0][0]) / l, (w[1][1] - w[0][1]) / l];
            return (lerp(w[0], w[1], left / l), d);
        }
        left -= l;
    }
    let n = line.len();
    if n < 2 {
        return (line.first().copied().unwrap_or([0.0, 0.0]), [1.0, 0.0]);
    }
    let l = dist(line[n - 2], line[n - 1]).max(1e-6);
    let d = [
        (line[n - 1][0] - line[n - 2][0]) / l,
        (line[n - 1][1] - line[n - 2][1]) / l,
    ];
    (line[n - 1], d)
}

/// Station of the place on `line` closest to `p`, and its distance.
pub fn station(line: &[P], p: P) -> (f32, f32) {
    let (mut at, mut best, mut acc) = (0.0, f32::MAX, 0.0);
    for w in line.windows(2) {
        let (q, t) = closest(p, w[0], w[1]);
        let l = dist(w[0], w[1]);
        if dist(q, p) < best {
            (at, best) = (acc + t * l, dist(q, p));
        }
        acc += l;
    }
    (at, best)
}

/// Even-odd point in polygon test.
pub fn inside(poly: &[P], p: P) -> bool {
    let mut c = false;
    let n = poly.len();
    for i in 0..n {
        let (a, b) = (poly[i], poly[(i + n - 1) % n]);
        if (a[1] > p[1]) != (b[1] > p[1]) {
            let x = (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0];
            if p[0] < x {
                c = !c;
            }
        }
    }
    c
}

/// Corners of a rectangle `rect` = (x, z, w, d) in local xz, rotated by `rot_deg` (yaw,
/// Godot `Basis(UP, rot)`) and moved to `pos`.
pub fn footprint(pos: P, rot_deg: f32, rect: [f32; 4]) -> [P; 4] {
    let (s, c) = rot_deg.to_radians().sin_cos();
    let local = [
        [rect[0], rect[1]],
        [rect[0] + rect[2], rect[1]],
        [rect[0] + rect[2], rect[1] + rect[3]],
        [rect[0], rect[1] + rect[3]],
    ];
    local.map(|l| [pos[0] + l[0] * c + l[1] * s, pos[1] - l[0] * s + l[1] * c])
}

/// Distance between two segments (0 when they cross).
pub fn seg_dist(a: P, b: P, c: P, d: P) -> f32 {
    if cross(a, b, c, d).is_some() {
        return 0.0;
    }
    [
        dist(closest(a, c, d).0, a),
        dist(closest(b, c, d).0, b),
        dist(closest(c, a, b).0, c),
        dist(closest(d, a, b).0, d),
    ]
    .into_iter()
    .fold(f32::INFINITY, f32::min)
}

/// true if the polygon `poly` comes closer than `half` to segment a-b.
pub fn poly_near_seg(poly: &[P], a: P, b: P, half: f32) -> bool {
    if inside(poly, a) || inside(poly, b) {
        return true;
    }
    let n = poly.len();
    (0..n).any(|i| seg_dist(poly[i], poly[(i + 1) % n], a, b) < half)
}

/// Polygon area (absolute).
pub fn area(poly: &[P]) -> f32 {
    let n = poly.len();
    let mut s = 0.0;
    for i in 0..n {
        let (a, b) = (poly[i], poly[(i + 1) % n]);
        s += a[0] * b[1] - b[0] * a[1];
    }
    (s * 0.5).abs()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn footprint_matches_godot_basis() {
        // rot 90: local +z (back) turns to world +x, like Basis(UP, PI/2) * (0, 0, 1).
        let f = footprint([0.0, 0.0], 90.0, [-1.0, -2.0, 2.0, 4.0]);
        let back = lerp(f[2], f[3], 0.5);
        assert!(
            (back[0] - 2.0).abs() < 1e-4 && back[1].abs() < 1e-4,
            "{back:?}"
        );
    }

    #[test]
    fn crossing() {
        let c = cross([0.0, 0.0], [2.0, 0.0], [1.0, -1.0], [1.0, 1.0]).unwrap();
        assert!((c.0 - 0.5).abs() < 1e-5 && (c.1 - 0.5).abs() < 1e-5);
        assert!(cross([0.0, 0.0], [1.0, 0.0], [0.0, 1.0], [1.0, 1.0]).is_none());
    }
}
