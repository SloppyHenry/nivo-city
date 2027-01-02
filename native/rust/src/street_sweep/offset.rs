//! Offset of a station chain by a distance, with folds at tight inner corners: where an
//! offset segment would run backwards, its stations collapse onto the intersection of
//! the neighboring offset lines (a wedge instead of crossed triangles).

/// One cross-section station of a sweep.
#[derive(Clone, Copy, Debug)]
pub struct Station {
    /// Base point (roadway edge) in xz.
    pub b: [f64; 2],
    /// Height of the base point.
    pub y: f64,
    /// Unit outward normal in xz.
    pub n: [f64; 2],
    /// Miter scale (1 on straight pieces, 1/cos(half turn) at polyline corners).
    pub m: f64,
    /// Profile scale (1 full curb, 0 none: arms without sidewalk).
    pub s: f64,
    /// Sidewalk width added to the last profile knot.
    pub w: f64,
    /// How far the outer edge of the sidewalk lies below its middle (m).
    pub fall: f64,
}

fn sub(a: [f64; 2], b: [f64; 2]) -> [f64; 2] {
    [a[0] - b[0], a[1] - b[1]]
}

fn dot(a: [f64; 2], b: [f64; 2]) -> f64 {
    a[0] * b[0] + a[1] * b[1]
}

fn len2(a: [f64; 2]) -> f64 {
    dot(a, a)
}

const TINY: f64 = 1e-10;

/// Direction of the nearest non-empty base segment ending at or before station `i`.
fn dir_before(st: &[Station], i: usize) -> Option<[f64; 2]> {
    (1..=i)
        .rev()
        .map(|j| sub(st[j].b, st[j - 1].b))
        .find(|d| len2(*d) > TINY)
}

/// Direction of the nearest non-empty base segment starting at or after station `i`.
fn dir_after(st: &[Station], i: usize) -> Option<[f64; 2]> {
    (i..st.len().saturating_sub(1))
        .map(|j| sub(st[j + 1].b, st[j].b))
        .find(|d| len2(*d) > TINY)
}

/// Direction of the offset line at point `i`: from its predecessor (or to its successor
/// with `ahead`), if that piece has length. Follows width changes along the run.
fn offset_dir(pts: &[[f64; 2]], i: usize, ahead: bool) -> Option<[f64; 2]> {
    let j = if ahead { i + 1 } else { i.checked_sub(1)? };
    let q = *pts.get(j)?;
    let d = if ahead {
        sub(q, pts[i])
    } else {
        sub(pts[i], q)
    };
    (len2(d) > TINY).then_some(d)
}

fn intersect(p: [f64; 2], d: [f64; 2], q: [f64; 2], e: [f64; 2]) -> Option<[f64; 2]> {
    let den = d[0] * e[1] - d[1] * e[0];
    if den.abs() < 1e-12 {
        return None;
    }
    let w = sub(q, p);
    let t = (w[0] * e[1] - w[1] * e[0]) / den;
    Some([p[0] + d[0] * t, p[1] + d[1] * t])
}

fn same(a: [f64; 2], b: [f64; 2]) -> bool {
    len2(sub(a, b)) < 1e-12
}

/// Offset points of all stations at distance `d`, folded where needed.
pub fn offset(st: &[Station], d: &[f64]) -> Vec<[f64; 2]> {
    let mut pts: Vec<[f64; 2]> = st
        .iter()
        .zip(d)
        .map(|(s, &d)| [s.b[0] + s.n[0] * s.m * d, s.b[1] + s.n[1] * s.m * d])
        .collect();
    if d.iter().all(|&v| v <= 0.0) || st.len() < 3 {
        return pts;
    }
    for _ in 0..st.len() * 2 {
        let Some(i) = (0..st.len() - 1).find(|&i| {
            let base = sub(st[i + 1].b, st[i].b);
            len2(base) > TINY && dot(sub(pts[i + 1], pts[i]), base) < -1e-9
        }) else {
            break;
        };
        fold(st, &mut pts, i);
    }
    pts
}

/// Collapses the run of equal points around segment `i`..`i+1` onto the intersection of
/// the offset lines before and after it.
fn fold(st: &[Station], pts: &mut [[f64; 2]], i: usize) {
    let mut lo = i;
    while lo > 0 && same(pts[lo - 1], pts[lo]) {
        lo -= 1;
    }
    let mut hi = i + 1;
    while hi + 1 < pts.len() && same(pts[hi + 1], pts[hi]) {
        hi += 1;
    }
    let q = if lo == 0 {
        pts[0]
    } else if hi + 1 == pts.len() {
        pts[hi]
    } else {
        let a = offset_dir(pts, lo - 1, false).or(dir_before(st, lo));
        let b = offset_dir(pts, hi + 1, true).or(dir_after(st, hi));
        match (a, b) {
            (Some(a), Some(b)) => intersect(pts[lo - 1], a, pts[hi + 1], b).unwrap_or(pts[lo]),
            _ => pts[lo],
        }
    };
    for p in pts.iter_mut().take(hi + 1).skip(lo) {
        *p = q;
    }
}
