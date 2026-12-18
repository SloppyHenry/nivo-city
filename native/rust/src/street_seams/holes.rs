//! Holes: points of the expected street footprint (band strips of the lines plus the
//! junction hulls) that no surface covers, grouped into connected patches.

use std::collections::{HashMap, HashSet};

use super::lines::Line;
use super::mesh::Mesh;
use super::report::Worst;

/// Sample spacing in m.
const CELL: f64 = 0.1;
/// Samples this close to the footprint border are skipped (numeric border noise).
const MARGIN: f64 = 0.03;
/// Patches smaller than this (m²) are noise at a seam, the gap measure covers them.
const MIN_AREA: f64 = 0.02;

fn inside_poly(poly: &[(f64, f64)], x: f64, z: f64) -> bool {
    let mut inside = false;
    let n = poly.len();
    for i in 0..n {
        let (a, b) = (poly[i], poly[(i + n - 1) % n]);
        if (a.1 > z) != (b.1 > z) && x < a.0 + (b.0 - a.0) * (z - a.1) / (b.1 - a.1) {
            inside = !inside;
        }
    }
    inside
}

fn border_dist(poly: &[(f64, f64)], x: f64, z: f64) -> f64 {
    let n = poly.len();
    let mut best = f64::INFINITY;
    for i in 0..n {
        let (a, b) = (poly[i], poly[(i + 1) % n]);
        let (dx, dz) = (b.0 - a.0, b.1 - a.1);
        let l2 = dx * dx + dz * dz;
        let t = if l2 < 1e-12 {
            0.0
        } else {
            (((x - a.0) * dx + (z - a.1) * dz) / l2).clamp(0.0, 1.0)
        };
        best = best.min(((x - a.0 - dx * t).powi(2) + (z - a.1 - dz * t).powi(2)).sqrt());
    }
    best
}

fn in_strip(line: &Line, x: f64, z: f64) -> bool {
    let (d, s) = line.nearest(x, z);
    d <= line.band - MARGIN && s >= line.w0 + MARGIN && s <= line.w1 - MARGIN
}

fn in_hull(hulls: &[Vec<(f64, f64)>], x: f64, z: f64) -> bool {
    hulls
        .iter()
        .any(|h| h.len() >= 3 && inside_poly(h, x, z) && border_dist(h, x, z) > MARGIN)
}

/// Uncovered footprint samples as grid cells.
fn missing(mesh: &Mesh, lines: &[Line], hulls: &[Vec<(f64, f64)>]) -> HashSet<(i64, i64)> {
    let mut out = HashSet::new();
    let visit = |x: f64, z: f64, out: &mut HashSet<(i64, i64)>| {
        let k = ((x / CELL).round() as i64, (z / CELL).round() as i64);
        if !out.contains(&k) && !mesh.covered(x, z, None, None) {
            out.insert(k);
        }
    };
    for line in lines {
        let mut s = line.w0;
        while s <= line.w1 {
            let (p, t) = line.at(s);
            let mut u = -line.band;
            while u <= line.band {
                let (x, z) = (p.0 - t.1 * u, p.1 + t.0 * u);
                let (gx, gz) = ((x / CELL).round() * CELL, (z / CELL).round() * CELL);
                if in_strip(line, gx, gz) {
                    visit(gx, gz, &mut out);
                }
                u += CELL;
            }
            s += CELL;
        }
    }
    for h in hulls {
        if h.len() < 3 {
            continue;
        }
        let x0 = h.iter().map(|p| p.0).fold(f64::INFINITY, f64::min);
        let x1 = h.iter().map(|p| p.0).fold(f64::NEG_INFINITY, f64::max);
        let z0 = h.iter().map(|p| p.1).fold(f64::INFINITY, f64::min);
        let z1 = h.iter().map(|p| p.1).fold(f64::NEG_INFINITY, f64::max);
        let (mut ix, ix1) = ((x0 / CELL).ceil() as i64, (x1 / CELL).floor() as i64);
        while ix <= ix1 {
            let mut iz = (z0 / CELL).ceil() as i64;
            while iz <= (z1 / CELL).floor() as i64 {
                let (x, z) = (ix as f64 * CELL, iz as f64 * CELL);
                if in_hull(std::slice::from_ref(h), x, z) {
                    visit(x, z, &mut out);
                }
                iz += 1;
            }
            ix += 1;
        }
    }
    out
}

/// Holes as connected patches; value = patch area in m².
pub fn holes(mesh: &Mesh, lines: &[Line], hulls: &[Vec<(f64, f64)>], worst: &mut Worst) {
    let cells = missing(mesh, lines, hulls);
    let mut seen: HashMap<(i64, i64), bool> = HashMap::new();
    for &start in &cells {
        if seen.contains_key(&start) {
            continue;
        }
        let mut stack = vec![start];
        seen.insert(start, true);
        let mut n = 0usize;
        while let Some(c) = stack.pop() {
            n += 1;
            for d in [
                (1, 0),
                (-1, 0),
                (0, 1),
                (0, -1),
                (1, 1),
                (-1, -1),
                (1, -1),
                (-1, 1),
            ] {
                let k = (c.0 + d.0, c.1 + d.1);
                if cells.contains(&k) && !seen.contains_key(&k) {
                    seen.insert(k, true);
                    stack.push(k);
                }
            }
        }
        let area = n as f64 * CELL * CELL;
        if area >= MIN_AREA {
            worst.add(area, start.0 as f64 * CELL, start.1 as f64 * CELL);
        }
    }
}
