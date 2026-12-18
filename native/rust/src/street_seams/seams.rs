//! Seam checks on the triangle soup: gaps and height steps at open edges, overlaps of
//! triangles of one layer, sliver triangles.

use std::collections::HashMap;

use super::mesh::{Mesh, Tri};
use super::report::Worst;

/// Largest distance (m) across an open edge that still counts as a gap, not as the
/// outer border of the street.
const GAP_REACH: f64 = 0.5;
/// Sine of the largest angle between the two edges of a slit (15°).
const SLIT_SIN: f64 = 0.2588;
/// Probe step across an open edge in m.
const GAP_STEP: f64 = 0.0025;
/// Spacing of the probes along an open edge in m.
const ALONG: f64 = 0.25;
/// Two layer triangles at different heights (bridge over street) don't overlap.
const LEVEL_EPS: f64 = 0.1;
/// Layers from this index on only cover (plazas, decks); they are not checked themselves.
pub const OTHER: usize = 3;
/// Sliver: 3D area below this (m²) or height over the longest edge below [`SLIVER_H`].
pub const SLIVER_AREA: f64 = 0.001;
const SLIVER_H: f64 = 0.003;

fn q(v: [f64; 3]) -> (i64, i64, i64) {
    let s = 1000.0;
    (
        (v[0] * s).round() as i64,
        (v[1] * s).round() as i64,
        (v[2] * s).round() as i64,
    )
}

/// Open edges: used by exactly one triangle of the whole soup (all layers together).
/// Returns (triangle id, corner a, corner b).
fn open_edges(mesh: &Mesh) -> Vec<(u32, usize, usize)> {
    type Key = ((i64, i64, i64), (i64, i64, i64));
    let mut count: HashMap<Key, (u32, u32, usize, usize)> = HashMap::new();
    for (id, t) in mesh.tris.iter().enumerate() {
        for k in 0..3 {
            let (a, b) = (q(t.p[k]), q(t.p[(k + 1) % 3]));
            let key = if a < b { (a, b) } else { (b, a) };
            let e = count.entry(key).or_insert((0, id as u32, k, (k + 1) % 3));
            e.0 += 1;
        }
    }
    count
        .into_values()
        .filter(|e| e.0 == 1)
        .map(|e| (e.1, e.2, e.3))
        .collect()
}

/// Gap and step along every open edge of a flat triangle.
pub fn gaps_and_steps(mesh: &Mesh, gap: &mut Worst, step: &mut Worst) {
    for (id, ka, kb) in open_edges(mesh) {
        let t = &mesh.tris[id as usize];
        if !t.is_flat() || t.layer >= OTHER {
            continue;
        }
        let (a, b, c) = (t.p[ka], t.p[kb], t.p[3 - ka - kb]);
        let (dx, dz) = (b[0] - a[0], b[2] - a[2]);
        let len = (dx * dx + dz * dz).sqrt();
        if len < 1e-4 {
            continue;
        }
        // Outward normal: away from the third corner.
        let mut n = (dz / len, -dx / len);
        if n.0 * (c[0] - a[0]) + n.1 * (c[2] - a[2]) > 0.0 {
            n = (-n.0, -n.1);
        }
        let parts = (len / ALONG).ceil().max(1.0) as usize;
        for p in 0..parts {
            let f = (p as f64 + 0.5) / parts as f64;
            let base = [a[0] + dx * f, a[1] + (b[1] - a[1]) * f, a[2] + dz * f];
            probe_across(mesh, t, id, base, n, gap, step);
        }
    }
}

fn probe_across(
    mesh: &Mesh,
    t: &Tri,
    id: u32,
    base: [f64; 3],
    n: (f64, f64),
    gap: &mut Worst,
    step: &mut Worst,
) {
    let mut d = GAP_STEP;
    while d <= GAP_REACH {
        let (x, z) = (base[0] + n.0 * d, base[2] + n.1 * d);
        if let Some(hit) = mesh.cover_id(x, z, id) {
            if d > GAP_STEP {
                // A slit only between nearly parallel edges; a wider angle is a corner
                // of open ground (two streets parting, a round square at a sidewalk).
                let e = mesh.edge_dir_near(hit, x, z);
                if (n.0 * e.0 + n.1 * e.1).abs() < SLIT_SIN {
                    gap.add(d - GAP_STEP * 0.5, x, z);
                }
            } else if let Some(s) = mesh.step_to(x, z, base[1], t.layer, id) {
                step.add(s, x, z);
            }
            return;
        }
        d += if d < 0.05 { GAP_STEP } else { 0.01 };
    }
}

/// Convex clip of triangle `a` by triangle `b` in xz; returns the polygon.
fn clip(a: &Tri, b: &Tri) -> Vec<(f64, f64)> {
    let mut poly: Vec<(f64, f64)> = a.p.iter().map(|v| (v[0], v[2])).collect();
    let orient = b.area2_xz().signum();
    for k in 0..3 {
        let (p, r) = (b.p[k], b.p[(k + 1) % 3]);
        let inside =
            |v: (f64, f64)| orient * ((r[0] - p[0]) * (v.1 - p[2]) - (r[2] - p[2]) * (v.0 - p[0]));
        let mut out = Vec::with_capacity(poly.len() + 2);
        for i in 0..poly.len() {
            let (u, w) = (poly[i], poly[(i + 1) % poly.len()]);
            let (fu, fw) = (inside(u), inside(w));
            if fu >= 0.0 {
                out.push(u);
            }
            if (fu >= 0.0) != (fw >= 0.0) {
                let s = fu / (fu - fw);
                out.push((u.0 + (w.0 - u.0) * s, u.1 + (w.1 - u.1) * s));
            }
        }
        poly = out;
        if poly.len() < 3 {
            return poly;
        }
    }
    poly
}

/// Overlap width (2·area / perimeter) and centroid of two triangles, if they overlap.
fn overlap(a: &Tri, b: &Tri) -> Option<(f64, f64, f64)> {
    let poly = clip(a, b);
    if poly.len() < 3 {
        return None;
    }
    let (mut area, mut per, mut cx, mut cz) = (0.0, 0.0, 0.0, 0.0);
    for i in 0..poly.len() {
        let (u, w) = (poly[i], poly[(i + 1) % poly.len()]);
        area += u.0 * w.1 - w.0 * u.1;
        per += ((w.0 - u.0).powi(2) + (w.1 - u.1).powi(2)).sqrt();
        cx += u.0;
        cz += u.1;
    }
    let area = area.abs() * 0.5;
    if area < 1e-6 || per < 1e-9 {
        return None;
    }
    let k = poly.len() as f64;
    let (cx, cz) = (cx / k, cz / k);
    let (ha, hb) = (a.height_at(cx, cz, 0.01)?, b.height_at(cx, cz, 0.01)?);
    if (ha - hb).abs() > LEVEL_EPS {
        return None;
    }
    Some((2.0 * area / per, cx, cz))
}

/// Overlaps of flat triangles within the same layer.
pub fn overlaps(mesh: &Mesh, worst: &mut Worst) {
    let mut cand = Vec::new();
    for (i, a) in mesh.tris.iter().enumerate() {
        if !a.is_flat() || a.layer >= OTHER {
            continue;
        }
        mesh.near_box(a.bbox(), &mut cand);
        for &j in &cand {
            let b = &mesh.tris[j as usize];
            if (j as usize) <= i || b.layer != a.layer || !b.is_flat() {
                continue;
            }
            if let Some((w, x, z)) = overlap(a, b) {
                worst.add(w, x, z);
            }
        }
    }
}

/// Triangles below the sliver thresholds.
pub fn slivers(mesh: &Mesh, worst: &mut Worst) {
    for t in mesh.tris.iter().filter(|t| t.layer < OTHER) {
        let area = t.area3();
        let mut longest: f64 = 0.0;
        for k in 0..3 {
            let (a, b) = (t.p[k], t.p[(k + 1) % 3]);
            let d = ((b[0] - a[0]).powi(2) + (b[1] - a[1]).powi(2) + (b[2] - a[2]).powi(2)).sqrt();
            longest = longest.max(d);
        }
        let h = if longest > 0.0 {
            2.0 * area / longest
        } else {
            0.0
        };
        if area < SLIVER_AREA || h < SLIVER_H {
            let x = (t.p[0][0] + t.p[1][0] + t.p[2][0]) / 3.0;
            let z = (t.p[0][2] + t.p[1][2] + t.p[2][2]) / 3.0;
            // Value: how far below the area threshold (larger = worse).
            worst.add(SLIVER_AREA - area.min(SLIVER_AREA) + 1e-9, x, z);
        }
    }
}
