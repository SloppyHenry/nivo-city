//! Triangles of a simple polygon by ear clipping.

use crate::plan_geo::P;

/// Indices of the triangles of `ring`, either winding; empty for less than three corners.
/// Crossing outlines still give triangles, only not exact ones.
pub fn triangles(ring: &[P]) -> Vec<usize> {
    let mut left: Vec<usize> = (0..ring.len()).collect();
    if left.len() > 1 && ring[0] == ring[ring.len() - 1] {
        left.pop();
    }
    if left.len() < 3 || ring.iter().any(|p| !p[0].is_finite() || !p[1].is_finite()) {
        return Vec::new();
    }
    if area(ring) < 0.0 {
        left.reverse();
    }
    let mut out = Vec::with_capacity((left.len() - 2) * 3);
    while left.len() > 3 {
        let n = left.len();
        let ear = (0..n)
            .find(|&i| is_ear(ring, &left, i))
            .unwrap_or_else(|| flattest(ring, &left));
        out.extend([left[(ear + n - 1) % n], left[ear], left[(ear + 1) % n]]);
        left.remove(ear);
    }
    out.extend(left);
    out
}

pub fn area(ring: &[P]) -> f32 {
    let n = ring.len();
    (0..n)
        .map(|i| {
            let (a, b) = (ring[i], ring[(i + 1) % n]);
            a[0] * b[1] - b[0] * a[1]
        })
        .sum::<f32>()
        * 0.5
}

fn cross(a: P, b: P, c: P) -> f32 {
    (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
}

fn corner(ring: &[P], left: &[usize], i: usize) -> [P; 3] {
    let n = left.len();
    [
        ring[left[(i + n - 1) % n]],
        ring[left[i]],
        ring[left[(i + 1) % n]],
    ]
}

fn is_ear(ring: &[P], left: &[usize], i: usize) -> bool {
    let [a, b, c] = corner(ring, left, i);
    if cross(a, b, c) <= 0.0 {
        return false;
    }
    !left.iter().any(|&k| {
        let p = ring[k];
        p != a
            && p != b
            && p != c
            && cross(a, b, p) >= 0.0
            && cross(b, c, p) >= 0.0
            && cross(c, a, p) >= 0.0
    })
}

fn flattest(ring: &[P], left: &[usize]) -> usize {
    let bend = |i: usize| {
        let [a, b, c] = corner(ring, left, i);
        cross(a, b, c).abs()
    };
    (0..left.len())
        .min_by(|&i, &k| bend(i).total_cmp(&bend(k)))
        .unwrap_or(0)
}
