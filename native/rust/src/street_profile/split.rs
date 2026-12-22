//! Junctions in the middle of a line: maps may let streets cross or end on another
//! street without a node there. Lines are cut at such points before the network solve
//! (so the place gets one height and a plateau) and joined again afterwards.
//!
//! Crossings are cut only between two computed lines: a stored profile or a forced
//! bridge or tunnel crossing another street is an over- or underpass. A line end on the inside of another line
//! (T junction) is cut unless a stored profile keeps both on different levels.

use std::collections::HashMap;

use super::field::Field;
use super::line::dist;
use super::network::{CUT, Level, NO_NODE, NetLine, SNAP};

/// Edge length of the search cells in m.
const CELL: f32 = 32.0;
/// Cuts closer than this to a line end or to each other are dropped, in m.
const MIN_GAP: f32 = 1.5;

/// Pieces of all lines (cut at junctions) and per original line the range of its pieces.
pub fn cut(field: &Field, lines: &[NetLine]) -> (Vec<NetLine>, Vec<std::ops::Range<usize>>) {
    let stations = cut_stations(field, lines);
    let mut pieces = Vec::new();
    let mut ranges = Vec::with_capacity(lines.len());
    for (l, cuts) in lines.iter().zip(stations) {
        let start = pieces.len();
        let parts = split_at(&l.pts, &cuts);
        let last = parts.len().saturating_sub(1);
        let inner = if l.nodes[0] == NO_NODE { NO_NODE } else { CUT };
        for (k, pts) in parts.into_iter().enumerate() {
            pieces.push(NetLine {
                pts,
                fixed: l.fixed,
                separate: l.separate,
                nodes: [
                    if k == 0 { l.nodes[0] } else { inner },
                    if k == last { l.nodes[1] } else { inner },
                ],
                limit: l.limit,
                half: l.half,
                round: l.round,
            });
        }
        ranges.push(start..pieces.len());
    }
    (pieces, ranges)
}

/// Joins the solved pieces back into one point list per original line.
pub fn join(pieces: &[Vec<[f32; 3]>], ranges: &[std::ops::Range<usize>]) -> Vec<Vec<[f32; 3]>> {
    ranges
        .iter()
        .map(|r| {
            let mut out: Vec<[f32; 3]> = Vec::new();
            for p in &pieces[r.clone()] {
                let skip = usize::from(!out.is_empty());
                out.extend(p.iter().skip(skip));
            }
            simplify(&out)
        })
        .collect()
}

/// Height tolerance when dropping points, in m.
const DROP_TOL: f32 = 0.03;
/// Largest sideways offset in m of a point that still counts as on the straight line.
const STRAIGHT_TOL: f32 = 0.005;

/// Drops points that lie on the straight xz line between their kept neighbors and whose
/// height that line describes within [`DROP_TOL`] (cut and plateau points on a straight,
/// evenly graded street). Corners stay; the grade limit holds for every chord.
fn simplify(pts: &[[f32; 3]]) -> Vec<[f32; 3]> {
    if pts.len() < 3 {
        return pts.to_vec();
    }
    let mut out = vec![pts[0]];
    for i in 1..pts.len() - 1 {
        let (a, p, b) = (out[out.len() - 1], pts[i], pts[i + 1]);
        let (la, lb) = (dist(xz(a), xz(p)), dist(xz(p), xz(b)));
        let ab = dist(xz(a), xz(b));
        let t = if ab > 1e-6 { la / ab } else { 0.0 };
        let on = [a[0] + (b[0] - a[0]) * t, a[2] + (b[2] - a[2]) * t];
        let straight = ab > 1e-6 && la + lb - ab < 0.01 && dist(on, xz(p)) < STRAIGHT_TOL;
        if !(straight && (p[1] - (a[1] + (b[1] - a[1]) * t)).abs() < DROP_TOL) {
            out.push(p);
        }
    }
    out.push(pts[pts.len() - 1]);
    out
}

/// Stations (m along the line) where each line is cut.
fn cut_stations(field: &Field, lines: &[NetLine]) -> Vec<Vec<f32>> {
    let acc: Vec<Vec<f32>> = lines.iter().map(|l| stations(&l.pts)).collect();
    let mut grid: HashMap<(i32, i32), Vec<(usize, usize)>> = HashMap::new();
    for (i, l) in lines.iter().enumerate() {
        for k in 0..l.pts.len().saturating_sub(1) {
            for c in cells(xz(l.pts[k]), xz(l.pts[k + 1]), SNAP) {
                grid.entry(c).or_default().push((i, k));
            }
        }
    }
    let mut cuts: Vec<Vec<f32>> = vec![Vec::new(); lines.len()];
    for (i, l) in lines.iter().enumerate() {
        for k in 0..l.pts.len().saturating_sub(1) {
            let (a, b) = (xz(l.pts[k]), xz(l.pts[k + 1]));
            for c in cells(a, b, SNAP) {
                for &(j, m) in grid.get(&c).into_iter().flatten() {
                    if j <= i || apart(l) || apart(&lines[j]) {
                        continue;
                    }
                    let (p, q) = (xz(lines[j].pts[m]), xz(lines[j].pts[m + 1]));
                    if let Some((t, u)) = intersect(a, b, p, q) {
                        cuts[i].push(acc[i][k] + t * dist(a, b));
                        cuts[j].push(acc[j][m] + u * dist(p, q));
                    }
                }
            }
        }
        for end in [l.pts[0], l.pts[l.pts.len() - 1]] {
            let e = xz(end);
            for &(j, m) in grid.get(&cell(e)).into_iter().flatten() {
                if j == i {
                    continue;
                }
                let (from, to) = (lines[j].pts[m], lines[j].pts[m + 1]);
                let (p, q) = (xz(from), xz(to));
                let (d, u) = foot(e, p, q);
                let there = Level::of(field, &lines[j], lerp3(from, to, u));
                if d < SNAP && !Level::of(field, l, end).apart(there) {
                    cuts[j].push(acc[j][m] + u * dist(p, q));
                }
            }
        }
    }
    cuts.iter_mut()
        .zip(&acc)
        .map(|(c, a)| clean(c, *a.last().unwrap_or(&0.0)))
        .collect()
}

/// Lines whose crossings are over- or underpasses: stored profiles, forced bridges
/// and tunnels.
fn apart(l: &NetLine) -> bool {
    l.fixed || l.separate
}

/// Sorted, without duplicates and without cuts near the ends.
fn clean(c: &mut [f32], total: f32) -> Vec<f32> {
    c.sort_by(f32::total_cmp);
    let mut out: Vec<f32> = Vec::new();
    for &s in c.iter() {
        if s < MIN_GAP || s > total - MIN_GAP || out.last().is_some_and(|l| s - l < MIN_GAP) {
            continue;
        }
        out.push(s);
    }
    out
}

/// The polyline cut at the stations (heights interpolated).
fn split_at(pts: &[[f32; 3]], cuts: &[f32]) -> Vec<Vec<[f32; 3]>> {
    let mut out = Vec::with_capacity(cuts.len() + 1);
    let mut cur: Vec<[f32; 3]> = vec![pts[0]];
    let mut acc = 0.0;
    let mut next = cuts.iter().peekable();
    for w in pts.windows(2) {
        let l = dist(xz(w[0]), xz(w[1]));
        while let Some(&&s) = next.peek() {
            if s > acc + l {
                break;
            }
            let t = if l > 1e-6 { (s - acc) / l } else { 0.0 };
            let p = lerp3(w[0], w[1], t);
            cur.push(p);
            out.push(std::mem::replace(&mut cur, vec![p]));
            next.next();
        }
        acc += l;
        cur.push(w[1]);
    }
    out.push(cur);
    out.retain(|p| p.len() >= 2);
    out
}

fn stations(pts: &[[f32; 3]]) -> Vec<f32> {
    let mut acc = vec![0.0];
    for w in pts.windows(2) {
        acc.push(acc[acc.len() - 1] + dist(xz(w[0]), xz(w[1])));
    }
    acc
}

/// Proper crossing of a–b with p–q: (t, u) along both pieces.
fn intersect(a: [f32; 2], b: [f32; 2], p: [f32; 2], q: [f32; 2]) -> Option<(f32, f32)> {
    let r = [b[0] - a[0], b[1] - a[1]];
    let s = [q[0] - p[0], q[1] - p[1]];
    let den = r[0] * s[1] - r[1] * s[0];
    if den.abs() < 1e-9 {
        return None;
    }
    let ap = [p[0] - a[0], p[1] - a[1]];
    let t = (ap[0] * s[1] - ap[1] * s[0]) / den;
    let u = (ap[0] * r[1] - ap[1] * r[0]) / den;
    ((0.0..=1.0).contains(&t) && (0.0..=1.0).contains(&u)).then_some((t, u))
}

/// Distance of e to the piece p–q and position of the foot (0..1).
fn foot(e: [f32; 2], p: [f32; 2], q: [f32; 2]) -> (f32, f32) {
    let d = [q[0] - p[0], q[1] - p[1]];
    let len2 = d[0] * d[0] + d[1] * d[1];
    let u = if len2 < 1e-12 {
        0.0
    } else {
        (((e[0] - p[0]) * d[0] + (e[1] - p[1]) * d[1]) / len2).clamp(0.0, 1.0)
    };
    (dist(e, [p[0] + d[0] * u, p[1] + d[1] * u]), u)
}

fn xz(p: [f32; 3]) -> [f32; 2] {
    [p[0], p[2]]
}

fn lerp3(a: [f32; 3], b: [f32; 3], t: f32) -> [f32; 3] {
    [
        a[0] + (b[0] - a[0]) * t,
        a[1] + (b[1] - a[1]) * t,
        a[2] + (b[2] - a[2]) * t,
    ]
}

fn cell(p: [f32; 2]) -> (i32, i32) {
    ((p[0] / CELL).floor() as i32, (p[1] / CELL).floor() as i32)
}

/// All cells the piece a–b (grown by `pad`) touches.
fn cells(a: [f32; 2], b: [f32; 2], pad: f32) -> Vec<(i32, i32)> {
    let lo = cell([a[0].min(b[0]) - pad, a[1].min(b[1]) - pad]);
    let hi = cell([a[0].max(b[0]) + pad, a[1].max(b[1]) + pad]);
    let mut out = Vec::new();
    for x in lo.0..=hi.0 {
        for z in lo.1..=hi.1 {
            out.push((x, z));
        }
    }
    out
}
