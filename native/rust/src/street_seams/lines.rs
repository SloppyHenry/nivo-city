//! Measures along the street center lines: roadway width and its swing, kinks of the
//! roadway edge lines.

use super::mesh::Mesh;
use super::report::Worst;

/// Station spacing along a center line in m.
const STATION: f64 = 0.5;
/// Neighbors on each side for the reference turn of the kink measure.
const KINK_WINDOW: usize = 4;

/// One street edge of the network as the checker sees it.
pub struct Line {
    pub pts: Vec<[f64; 3]>,
    pub half: f64,
    pub band: f64,
    /// Arc range of the own ribbon (outside the junction areas).
    pub s0: f64,
    pub s1: f64,
    /// Arc range of the own sidewalk.
    pub w0: f64,
    pub w1: f64,
}

impl Line {
    /// Point (x, z) and unit tangent at arc length `s`.
    pub fn at(&self, s: f64) -> ((f64, f64), (f64, f64)) {
        let mut acc = 0.0;
        let n = self.pts.len();
        for j in 0..n - 1 {
            let (a, b) = (self.pts[j], self.pts[j + 1]);
            let (dx, dz) = (b[0] - a[0], b[2] - a[2]);
            let len = (dx * dx + dz * dz).sqrt();
            if len > 1e-9 && (acc + len >= s || j == n - 2) {
                let t = ((s - acc) / len).clamp(0.0, 1.0);
                return ((a[0] + dx * t, a[2] + dz * t), (dx / len, dz / len));
            }
            acc += len;
        }
        ((self.pts[0][0], self.pts[0][2]), (1.0, 0.0))
    }

    /// Distance in xz to the polyline and the arc length of the nearest point.
    pub fn nearest(&self, x: f64, z: f64) -> (f64, f64) {
        let (mut best, mut best_s, mut acc) = (f64::INFINITY, 0.0, 0.0);
        for w in self.pts.windows(2) {
            let (dx, dz) = (w[1][0] - w[0][0], w[1][2] - w[0][2]);
            let l2 = dx * dx + dz * dz;
            let t = if l2 < 1e-12 {
                0.0
            } else {
                (((x - w[0][0]) * dx + (z - w[0][2]) * dz) / l2).clamp(0.0, 1.0)
            };
            let (px, pz) = (w[0][0] + dx * t, w[0][2] + dz * t);
            let d = ((x - px).powi(2) + (z - pz).powi(2)).sqrt();
            if d < best {
                best = d;
                best_s = acc + t * l2.sqrt();
            }
            acc += l2.sqrt();
        }
        (best, best_s)
    }
}

/// Distance from the center at which the asphalt ends along (dx, dz); None if the
/// center itself is not asphalt.
fn reach(mesh: &Mesh, p: (f64, f64), d: (f64, f64), max: f64) -> Option<f64> {
    if !mesh.covered(p.0, p.1, Some(0), None) {
        return None;
    }
    let mut lo = 0.0;
    let mut hi = lo;
    while hi < max {
        hi += 0.05;
        if !mesh.covered(p.0 + d.0 * hi, p.1 + d.1 * hi, Some(0), None) {
            break;
        }
        lo = hi;
    }
    for _ in 0..16 {
        let mid = 0.5 * (lo + hi);
        if mesh.covered(p.0 + d.0 * mid, p.1 + d.1 * mid, Some(0), None) {
            lo = mid;
        } else {
            hi = mid;
        }
    }
    Some(lo)
}

/// Width swing (max − min per line), width deviation from nominal and kinks of the
/// two roadway edge lines.
pub fn width_and_kinks(
    mesh: &Mesh,
    lines: &[Line],
    swing: &mut Worst,
    dev: &mut Worst,
    kink: &mut Worst,
) {
    for line in lines {
        if line.s1 - line.s0 < 2.0 * STATION {
            continue;
        }
        let (mut lo, mut hi) = (f64::INFINITY, f64::NEG_INFINITY);
        let mut edges: [Vec<(f64, f64)>; 2] = [Vec::new(), Vec::new()];
        let mut at = (0.0, 0.0);
        let mut s = line.s0 + STATION;
        while s <= line.s1 - STATION {
            let (p, t) = line.at(s);
            let left = (-t.1, t.0);
            let max = line.half + 1.0;
            let l = reach(mesh, p, left, max);
            let r = reach(mesh, p, (-left.0, -left.1), max);
            if let (Some(l), Some(r)) = (l, r) {
                let w = l + r;
                dev.add((w - 2.0 * line.half).abs(), p.0, p.1);
                if w < lo {
                    lo = w;
                    at = p;
                }
                hi = hi.max(w);
                edges[0].push((p.0 + left.0 * l, p.1 + left.1 * l));
                edges[1].push((p.0 - left.0 * r, p.1 - left.1 * r));
            }
            s += STATION;
        }
        if hi >= lo {
            swing.add(hi - lo, at.0, at.1);
        }
        for e in &edges {
            kinks_of(e, kink);
        }
    }
}

/// Kink at each station: turn minus the median turn of its neighbors (degrees).
fn kinks_of(pts: &[(f64, f64)], kink: &mut Worst) {
    if pts.len() < 3 {
        return;
    }
    let mut turns = Vec::with_capacity(pts.len());
    for w in pts.windows(3) {
        let a = (w[1].0 - w[0].0, w[1].1 - w[0].1);
        let b = (w[2].0 - w[1].0, w[2].1 - w[1].1);
        turns.push(
            (a.0 * b.1 - a.1 * b.0)
                .atan2(a.0 * b.0 + a.1 * b.1)
                .to_degrees(),
        );
    }
    for i in 0..turns.len() {
        let lo = i.saturating_sub(KINK_WINDOW);
        let hi = (i + KINK_WINDOW + 1).min(turns.len());
        let mut near: Vec<f64> = (lo..hi).filter(|&k| k != i).map(|k| turns[k]).collect();
        if near.is_empty() {
            continue;
        }
        near.sort_by(|a, b| a.total_cmp(b));
        let med = near[near.len() / 2];
        let p = pts[i + 1];
        kink.add((turns[i] - med).abs(), p.0, p.1);
    }
}
