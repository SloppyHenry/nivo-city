//! Holes: uncovered spots inside the band strips of the lines, and uncovered spots around
//! the junctions that street surfaces enclose (not connected to the open land around),
//! grouped into connected patches.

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

/// Margin around a junction footprint for the enclosure test in m.
const AROUND: f64 = 2.0;

/// Uncovered samples in the bounding box of `hull` (grown) that are not connected to
/// the box border: spots enclosed by street surfaces.
fn enclosed(mesh: &Mesh, hull: &[(f64, f64)], out: &mut HashSet<(i64, i64)>) {
    if hull.len() < 3 {
        return;
    }
    let lo_x =
        ((hull.iter().map(|p| p.0).fold(f64::INFINITY, f64::min) - AROUND) / CELL).floor() as i64;
    let hi_x = ((hull.iter().map(|p| p.0).fold(f64::NEG_INFINITY, f64::max) + AROUND) / CELL).ceil()
        as i64;
    let lo_z =
        ((hull.iter().map(|p| p.1).fold(f64::INFINITY, f64::min) - AROUND) / CELL).floor() as i64;
    let hi_z = ((hull.iter().map(|p| p.1).fold(f64::NEG_INFINITY, f64::max) + AROUND) / CELL).ceil()
        as i64;
    let mut open = HashSet::new();
    for ix in lo_x..=hi_x {
        for iz in lo_z..=hi_z {
            if !mesh.covered(ix as f64 * CELL, iz as f64 * CELL, None, None) {
                open.insert((ix, iz));
            }
        }
    }
    let mut stack: Vec<(i64, i64)> = open
        .iter()
        .copied()
        .filter(|c| c.0 == lo_x || c.0 == hi_x || c.1 == lo_z || c.1 == hi_z)
        .collect();
    let mut outside: HashSet<(i64, i64)> = stack.iter().copied().collect();
    while let Some(c) = stack.pop() {
        for d in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
            let k = (c.0 + d.0, c.1 + d.1);
            if open.contains(&k) && outside.insert(k) {
                stack.push(k);
            }
        }
    }
    out.extend(open.into_iter().filter(|c| !outside.contains(c)));
}

fn in_strip(line: &Line, x: f64, z: f64) -> bool {
    let (d, s) = line.nearest(x, z);
    d <= line.band - MARGIN && s >= line.w0 + MARGIN && s <= line.w1 - MARGIN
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
        enclosed(mesh, h, &mut out);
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
