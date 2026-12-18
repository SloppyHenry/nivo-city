//! Longitudinal profile of one street between two fixed end heights.
//!
//! 1. Terrain is sampled on a uniform grid along the line (at most [`STEP`] m apart).
//! 2. Grade limit: `hi` is the lowest cone of slope `g` over all samples (cuts hills),
//!    `lo` the highest (fills dips); their mean keeps the limit and balances cut and fill.
//! 3. The ends are fixed; within `flat` m of an end the profile stays at the end height
//!    (junction plateau). Both are imposed as cones and applied by clamping.
//! 4. Crests and sags are rounded by a box filter (twice, ≈ parabolic transition).
//!
//! Every step keeps the grade limit: the mean of two g-Lipschitz profiles, a box filter
//! and clamping between g-Lipschitz bounds are g-Lipschitz again.

use super::field::Field;

/// Largest sample spacing in m.
pub const STEP: f32 = 4.0;
/// Share of the class limit actually used (room for rounding errors).
pub const MARGIN: f32 = 0.97;
/// Height tolerance when thinning the output points, in m.
pub const TOLERANCE: f32 = 0.05;

/// Input for one line.
pub struct LineSpec<'a> {
    /// Polyline in the xz plane.
    pub pts: &'a [[f32; 2]],
    pub ya: f32,
    pub yb: f32,
    /// Grade limit of the class (share, 0.06 = 6 %).
    pub limit: f32,
    /// Plateau length at the start/end in m.
    pub flat_a: f32,
    pub flat_b: f32,
    /// Rounding half window in m (0 = none).
    pub round: f32,
}

/// Length of the polyline.
pub fn length(pts: &[[f32; 2]]) -> f32 {
    pts.windows(2).map(|w| dist(w[0], w[1])).sum()
}

pub fn dist(a: [f32; 2], b: [f32; 2]) -> f32 {
    ((b[0] - a[0]).powi(2) + (b[1] - a[1]).powi(2)).sqrt()
}

/// Profile as points (x, y, z): all original vertices plus the samples needed to
/// describe the heights within [`TOLERANCE`].
pub fn profile(field: &Field, spec: &LineSpec) -> Vec<[f32; 3]> {
    let total = length(spec.pts);
    if spec.pts.len() < 2 || total < 1e-3 {
        return spec.pts.iter().map(|p| [p[0], spec.ya, p[1]]).collect();
    }
    let n = (total / STEP).ceil().max(1.0) as usize;
    let du = total / n as f32;
    let xz: Vec<[f32; 2]> = (0..=n).map(|i| point_at(spec.pts, i as f32 * du)).collect();
    let t: Vec<f32> = xz.iter().map(|p| field.target(p[0], p[1])).collect();
    let mut ys = heights(&t, du, spec);
    if field.water.is_some() {
        let floor: Vec<f32> = xz.iter().map(|p| field.floor(p[0], p[1])).collect();
        let g = spec.limit.max(0.0) * MARGIN;
        lift_to_floor(&mut ys, &floor, du, g);
        // Within reach of the ends only: a piece too short for its ramps stays lower
        // instead of getting steeper than its class allows.
        clamp_cones(&mut ys, du, g, spec);
        let n = ys.len();
        ys[0] = spec.ya;
        ys[n - 1] = spec.yb;
    }
    merge(spec, &xz, &ys, du)
}

/// Raises `y` onto the highest cone (slope `g`) over the floors (water clearance), so a
/// street crosses water as a bridge with ramps instead of running through it. The ends
/// stay; if they are too low for the ramps, the caller sees the grade.
pub fn lift_to_floor(y: &mut [f32], floor: &[f32], du: f32, g: f32) {
    if floor.iter().all(|f| !f.is_finite()) || y.len() < 2 {
        return;
    }
    let cone = envelope(floor, g * du, f32::max);
    let n = y.len();
    for (v, c) in y.iter_mut().zip(&cone).take(n - 1).skip(1) {
        *v = v.max(*c);
    }
}

/// Heights on the uniform grid with spacing `du` from the terrain targets `t`.
pub fn heights(t: &[f32], du: f32, spec: &LineSpec) -> Vec<f32> {
    let g = spec.limit.max(0.0) * MARGIN;
    let step = g * du;
    let hi = envelope(t, step, f32::min);
    let lo = envelope(t, step, f32::max);
    let mut y: Vec<f32> = hi.iter().zip(&lo).map(|(a, b)| 0.5 * (a + b)).collect();
    clamp_cones(&mut y, du, g, spec);
    let k = (spec.round / du).round() as usize;
    if k >= 1 {
        y = box_filter(&box_filter(&y, k), k);
        clamp_cones(&mut y, du, g, spec);
    }
    // Ends stay fixed even if the limit can't be kept (the caller sees the grade).
    let n = y.len();
    y[0] = spec.ya;
    y[n - 1] = spec.yb;
    y
}

/// Lowest (`pick` = min) or highest (max) cone envelope of slope `step` per sample.
fn envelope(t: &[f32], step: f32, pick: fn(f32, f32) -> f32) -> Vec<f32> {
    let sign = if pick(1.0, 0.0) > 0.5 { -1.0 } else { 1.0 };
    let mut e = t.to_vec();
    for i in 1..e.len() {
        e[i] = pick(e[i], e[i - 1] + sign * step);
    }
    for i in (0..e.len().saturating_sub(1)).rev() {
        e[i] = pick(e[i], e[i + 1] + sign * step);
    }
    e
}

/// Fixed ends with plateaus: every height lies within the cones of both ends.
fn clamp_cones(y: &mut [f32], du: f32, g: f32, spec: &LineSpec) {
    let last = (y.len() - 1) as f32 * du;
    for (i, v) in y.iter_mut().enumerate() {
        let s = i as f32 * du;
        let da = g * (s - spec.flat_a).max(0.0);
        let db = g * (last - s - spec.flat_b).max(0.0);
        let upper = (spec.ya + da).min(spec.yb + db);
        let lower = (spec.ya - da).max(spec.yb - db);
        *v = v.min(upper).max(lower);
    }
}

/// Moving average over 2k+1 samples; beyond the ends the end value continues.
fn box_filter(y: &[f32], k: usize) -> Vec<f32> {
    let n = y.len() as i64;
    let at = |i: i64| y[i.clamp(0, n - 1) as usize];
    let w = (2 * k + 1) as f32;
    let mut sum: f32 = (-(k as i64)..=k as i64).map(at).sum();
    let mut out = Vec::with_capacity(y.len());
    for i in 0..n {
        out.push(sum / w);
        sum += at(i + k as i64 + 1) - at(i - k as i64);
    }
    out
}

/// Point at distance `s` along the polyline.
pub fn point_at(pts: &[[f32; 2]], s: f32) -> [f32; 2] {
    let mut acc = 0.0;
    for w in pts.windows(2) {
        let l = dist(w[0], w[1]);
        if acc + l >= s && l > 1e-9 {
            let t = ((s - acc) / l).clamp(0.0, 1.0);
            return [
                w[0][0] + (w[1][0] - w[0][0]) * t,
                w[0][1] + (w[1][1] - w[0][1]) * t,
            ];
        }
        acc += l;
    }
    pts[pts.len() - 1]
}

/// Original vertices, grid samples and the plateau ends by station, then thinned:
/// vertices and plateau ends always stay (every output piece is straight in xz and the
/// plateaus stay exactly flat).
fn merge(spec: &LineSpec, xz: &[[f32; 2]], ys: &[f32], du: f32) -> Vec<[f32; 3]> {
    let pts = spec.pts;
    let mut items: Vec<(f32, [f32; 2], bool)> = Vec::with_capacity(pts.len() + xz.len() + 2);
    let mut acc = 0.0;
    for (i, p) in pts.iter().enumerate() {
        if i > 0 {
            acc += dist(pts[i - 1], *p);
        }
        items.push((acc, *p, true));
    }
    let total = acc;
    for (i, p) in xz.iter().enumerate().take(xz.len() - 1).skip(1) {
        items.push((i as f32 * du, *p, false));
    }
    let (fa, fb) = (spec.flat_a, total - spec.flat_b);
    for f in [fa, fb] {
        if f > 1e-3 && f < total - 1e-3 && fa <= fb {
            items.push((f, point_at(pts, f), true));
        }
    }
    items.sort_by(|a, b| a.0.total_cmp(&b.0));
    let y_at = |s: f32| plateau_y(s, ys, du, (fa, spec.ya), (fb, spec.yb));
    let sy: Vec<(f32, f32, [f32; 2], bool)> = items
        .iter()
        .map(|(s, p, keep)| (*s, y_at(s.min(total)), *p, *keep))
        .collect();
    let mut keep: Vec<bool> = sy.iter().map(|e| e.3).collect();
    thin(&sy, 0, sy.len() - 1, &mut keep);
    sy.iter()
        .zip(keep)
        .filter(|(_, k)| *k)
        .map(|(e, _)| [e.2[0], e.1, e.2[1]])
        .collect()
}

/// Height at station `s`: grid interpolation, exactly flat on the plateaus; in the grid
/// piece that a plateau end cuts, linear from the plateau end (keeps the grade limit).
fn plateau_y(s: f32, ys: &[f32], du: f32, a: (f32, f32), b: (f32, f32)) -> f32 {
    if s <= a.0 && a.0 <= b.0 {
        return a.1;
    }
    if s >= b.0 && a.0 <= b.0 {
        return b.1;
    }
    let f = (s / du).clamp(0.0, (ys.len() - 1) as f32);
    let i = (f.floor() as usize).min(ys.len().saturating_sub(2));
    let j = (i + 1).min(ys.len() - 1);
    let (mut s0, mut y0) = (i as f32 * du, ys[i]);
    let (mut s1, mut y1) = (j as f32 * du, ys[j]);
    if s0 < a.0 && a.0 <= b.0 {
        (s0, y0) = a;
    }
    if s1 > b.0 && a.0 <= b.0 {
        (s1, y1) = b;
    }
    if s1 - s0 < 1e-6 {
        return y0;
    }
    y0 + (y1 - y0) * ((s - s0) / (s1 - s0)).clamp(0.0, 1.0)
}

/// Douglas–Peucker in (station, height), splitting at kept vertices first.
fn thin(sy: &[(f32, f32, [f32; 2], bool)], a: usize, b: usize, keep: &mut [bool]) {
    if b <= a + 1 {
        return;
    }
    let (sa, ya) = (sy[a].0, sy[a].1);
    let (sb, yb) = (sy[b].0, sy[b].1);
    let mut worst = 0.0;
    let mut at = a;
    for (i, e) in sy.iter().enumerate().take(b).skip(a + 1) {
        if e.3 {
            at = i;
            worst = f32::INFINITY;
            break;
        }
        let t = if sb - sa > 1e-6 {
            (e.0 - sa) / (sb - sa)
        } else {
            0.0
        };
        let d = (e.1 - (ya + (yb - ya) * t)).abs();
        if d > worst {
            worst = d;
            at = i;
        }
    }
    if worst > TOLERANCE {
        keep[at] = true;
        thin(sy, a, at, keep);
        thin(sy, at, b, keep);
    }
}
