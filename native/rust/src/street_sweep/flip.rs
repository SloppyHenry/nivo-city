//! Delaunay edge flips for a triangulated polygon (needle triangles of ear clipping).
//! Inner edges are flipped where the quad is convex and the opposite corner lies inside
//! the circumcircle; outline edges stay.

use std::collections::HashMap;

const ROUNDS: usize = 8;

fn cross(o: [f64; 2], a: [f64; 2], b: [f64; 2]) -> f64 {
    (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
}

fn in_circle(a: [f64; 2], b: [f64; 2], c: [f64; 2], d: [f64; 2]) -> bool {
    let (pa, pb, pc) = (
        [a[0] - d[0], a[1] - d[1]],
        [b[0] - d[0], b[1] - d[1]],
        [c[0] - d[0], c[1] - d[1]],
    );
    let l = |p: [f64; 2]| p[0] * p[0] + p[1] * p[1];
    let x = |p: [f64; 2], q: [f64; 2]| p[0] * q[1] - p[1] * q[0];
    let det = l(pa) * x(pb, pc) - l(pb) * x(pa, pc) + l(pc) * x(pa, pb);
    det * cross(a, b, c) > 1e-9
}

fn other(t: [u32; 3], a: u32, b: u32) -> u32 {
    *t.iter().find(|&&v| v != a && v != b).unwrap_or(&t[0])
}

/// Improves triangles `tris` (indices into `pts`) in place.
pub fn improve(pts: &[[f64; 2]], tris: &mut [[u32; 3]]) {
    for _ in 0..ROUNDS {
        let mut edges: HashMap<(u32, u32), Vec<usize>> = HashMap::new();
        for (k, t) in tris.iter().enumerate() {
            for j in 0..3 {
                let (a, b) = (t[j], t[(j + 1) % 3]);
                edges.entry((a.min(b), a.max(b))).or_default().push(k);
            }
        }
        let mut used = vec![false; tris.len()];
        let mut any = false;
        let mut keys: Vec<_> = edges.into_iter().filter(|(_, v)| v.len() == 2).collect();
        keys.sort_unstable_by_key(|(k, _)| *k);
        for ((a, b), ks) in keys {
            let (k0, k1) = (ks[0], ks[1]);
            if used[k0] || used[k1] {
                continue;
            }
            let (c, d) = (other(tris[k0], a, b), other(tris[k1], a, b));
            let (pa, pb, pc, pd) = (
                pts[a as usize],
                pts[b as usize],
                pts[c as usize],
                pts[d as usize],
            );
            if !in_circle(pa, pb, pc, pd) {
                continue;
            }
            if cross(pa, pb, pc) * cross(pa, pb, pd) >= 0.0
                || cross(pc, pd, pa) * cross(pc, pd, pb) >= 0.0
            {
                continue;
            }
            tris[k0] = [c, d, a];
            tris[k1] = [d, c, b];
            used[k0] = true;
            used[k1] = true;
            any = true;
        }
        if !any {
            break;
        }
    }
}
