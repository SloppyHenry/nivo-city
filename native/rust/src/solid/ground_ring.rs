//! Outline of raster cells as a polygon with few corners; part of [`super::ground_plan`].

use super::ground_plan::{CELL, P, Raster};
use crate::plan_geo::area;

/// A corner may be off by this much (m): enough for the steps of a slanted wall, then less and
/// less for thin things that would lose more than [`LOST`] of their area.
const BENDS: [f32; 3] = [0.36, 0.23, 0.1];
const LOST: f32 = 0.2;

/// Outline of the cells `part` (connected, without holes), straightened.
pub(super) fn outline(r: &Raster, part: &[usize]) -> Vec<P> {
    let w = r.n[0] + 1;
    let mut on = vec![false; r.len()];
    for c in part {
        on[*c] = true;
    }
    // Corner to the next corner, the cells on the same side all the way.
    let mut next = std::collections::HashMap::new();
    for c in part {
        let (i, j) = (c % r.n[0], c / r.n[0]);
        let k = j * w + i;
        let mut edge = |free: bool, a: usize, b: usize| {
            if free {
                next.insert(a, b);
            }
        };
        edge(!on[c - r.n[0]], k, k + 1);
        edge(!on[c + 1], k + 1, k + w + 1);
        edge(!on[c + r.n[0]], k + w + 1, k + w);
        edge(!on[c - 1], k + w, k);
    }
    let start = part.iter().min().map_or(0, |c| c / r.n[0] * w + c % r.n[0]);
    let (mut ring, mut k) = (Vec::new(), start);
    while let Some(to) = next.remove(&k) {
        ring.push([0, 1].map(|d| r.from[d] + [k % w, k / w][d] as f32 * CELL));
        k = to;
    }
    let keeps = |p: &Vec<P>| (area(p).abs() / area(&ring).abs() - 1.0).abs() < LOST;
    let mut lines = BENDS.iter().map(|bend| straight(&ring, *bend));
    lines.find(keeps).unwrap_or(ring)
}

/// `ring` with the fewest corners that stay within `bend` (Douglas-Peucker).
fn straight(ring: &[P], bend: f32) -> Vec<P> {
    let far = |a: P| {
        let d = |p: &P| (p[0] - a[0]).powi(2) + (p[1] - a[1]).powi(2);
        (0..ring.len())
            .max_by(|x, y| d(&ring[*x]).total_cmp(&d(&ring[*y])))
            .unwrap_or(0)
    };
    let first = far(ring[0]);
    let turned: Vec<P> = (0..=ring.len())
        .map(|i| ring[(first + i) % ring.len()])
        .collect();
    let second = (far(ring[first]) + ring.len() - first) % ring.len();
    let mut keep = vec![false; turned.len()];
    keep[0] = true;
    let mut todo = vec![(0, second), (second, ring.len())];
    while let Some((a, b)) = todo.pop() {
        keep[a] = true;
        let (p, q) = (turned[a], turned[b]);
        let d = [q[0] - p[0], q[1] - p[1]];
        let long = (d[0] * d[0] + d[1] * d[1]).sqrt().max(1e-6);
        let off = |v: P| ((v[0] - p[0]) * d[1] - (v[1] - p[1]) * d[0]).abs() / long;
        let most = (a + 1..b).max_by(|x, y| off(turned[*x]).total_cmp(&off(turned[*y])));
        if let Some(m) = most.filter(|m| off(turned[*m]) > bend) {
            todo.extend([(a, m), (m, b)]);
        }
    }
    let kept = turned.iter().zip(keep).take(ring.len());
    kept.filter(|(_, k)| *k).map(|(p, _)| *p).collect()
}
