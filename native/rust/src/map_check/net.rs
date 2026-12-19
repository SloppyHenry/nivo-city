//! Street network: separate parts (union-find over nodes, crossings and squares) and loose
//! ends (dead ends that are not at a gate, turning circle, square or another street).

use super::index::{EdgeIndex, Filter, accepts, seg_dist};
use super::input::{Input, Kind, Out};

/// A start counts as "at a street" within this distance (placeholder start / set start).
pub const START_NEAR: f32 = 30.0;
pub const START_MAX: f32 = 40.0;

struct Union {
    parent: Vec<usize>,
}

impl Union {
    fn new(n: usize) -> Self {
        Union {
            parent: (0..n).collect(),
        }
    }

    fn find(&mut self, mut x: usize) -> usize {
        while self.parent[x] != x {
            self.parent[x] = self.parent[self.parent[x]];
            x = self.parent[x];
        }
        x
    }

    fn join(&mut self, a: usize, b: usize) {
        let (ra, rb) = (self.find(a), self.find(b));
        if ra != rb {
            self.parent[rb] = ra;
        }
    }
}

/// Degree of every node over the drivable segments.
pub fn degrees(inp: &Input) -> Vec<u32> {
    let mut deg = vec![0u32; inp.node_count];
    for s in inp.segs.iter().filter(|s| accepts(s, Filter::Drivable)) {
        for n in [s.a, s.b] {
            if n < deg.len() {
                deg[n] += 1;
            }
        }
    }
    deg
}

/// Separate network parts: every drivable part apart from the main one (the start's part,
/// otherwise the largest) is reported once at its middle with its segment count.
pub fn islands(inp: &Input, idx: &EdgeIndex, out: &mut Out) {
    let n = inp.node_count + inp.plazas.len();
    let mut u = Union::new(n);
    for s in inp.segs.iter().filter(|s| accepts(s, Filter::Drivable)) {
        if s.a >= inp.node_count || s.b >= inp.node_count || s.count < 2 {
            continue;
        }
        u.join(s.a, s.b);
        for (node, p) in [
            (s.a, inp.pts[s.start]),
            (s.b, inp.pts[s.start + s.count - 1]),
        ] {
            if let Some(pi) = inp.plazas.iter().position(|pl| pl.contains(p[0], p[1])) {
                u.join(node, inp.node_count + pi);
            }
        }
    }
    join_crossings(inp, idx, &mut u);
    let mut size: std::collections::HashMap<usize, usize> = Default::default();
    let mut first: std::collections::HashMap<usize, usize> = Default::default();
    for (si, s) in inp.segs.iter().enumerate() {
        if accepts(s, Filter::Drivable) && s.a < inp.node_count && s.count >= 2 {
            let r = u.find(s.a);
            *size.entry(r).or_default() += 1;
            first.entry(r).or_insert(si);
        }
    }
    if size.len() < 2 {
        return;
    }
    let main = start_root(inp, &mut u).unwrap_or_else(|| {
        let best = size
            .iter()
            .max_by_key(|(r, c)| (**c, std::cmp::Reverse(first[*r])));
        *best.map(|(r, _)| r).unwrap_or(&0)
    });
    let mut parts: Vec<(usize, usize)> = size
        .iter()
        .filter(|(r, _)| **r != main)
        .map(|(r, c)| (first[r], *c))
        .collect();
    parts.sort();
    for (si, count) in parts {
        let s = &inp.segs[si];
        let m = inp.pts[s.start + s.count / 2];
        out.add(Kind::Island, [m[0], m[1]], count as f32, 0.0);
    }
}

/// Edges of different segments that cross or touch (0.5 m) belong to one part.
fn join_crossings(inp: &Input, idx: &EdgeIndex, u: &mut Union) {
    for list in idx.cells.values() {
        for (i, e) in list.iter().enumerate() {
            let se = &inp.segs[e.seg];
            if !accepts(se, Filter::Drivable) {
                continue;
            }
            for f in &list[i + 1..] {
                let sf = &inp.segs[f.seg];
                if f.seg == e.seg || !accepts(sf, Filter::Drivable) {
                    continue;
                }
                if u.find(se.a) == u.find(sf.a) {
                    continue;
                }
                let (a, b) = (inp.pts[e.p], inp.pts[e.p + 1]);
                let (c, d) = (inp.pts[f.p], inp.pts[f.p + 1]);
                if touch(a, b, c, d) {
                    u.join(se.a, sf.a);
                }
            }
        }
    }
}

fn touch(a: [f32; 3], b: [f32; 3], c: [f32; 3], d: [f32; 3]) -> bool {
    let (rx, rz) = (b[0] - a[0], b[1] - a[1]);
    let (sx, sz) = (d[0] - c[0], d[1] - c[1]);
    let den = rx * sz - rz * sx;
    if den.abs() > 1e-9 {
        let (qx, qz) = (c[0] - a[0], c[1] - a[1]);
        let t = (qx * sz - qz * sx) / den;
        let v = (qx * rz - qz * rx) / den;
        if (-1e-4..=1.0001).contains(&t) && (-1e-4..=1.0001).contains(&v) {
            return true;
        }
    }
    seg_dist([c[0], c[1]], a, b).0 <= 0.5 || seg_dist([a[0], a[1]], c, d).0 <= 0.5
}

/// Part of the nearest drivable street to the start, if the start is at a street.
fn start_root(inp: &Input, u: &mut Union) -> Option<usize> {
    let p = [inp.start.x, inp.start.z];
    let mut best = (START_MAX, None);
    for s in inp.segs.iter().filter(|s| accepts(s, Filter::Drivable)) {
        if s.a >= inp.node_count {
            continue;
        }
        for w in inp.line(s).windows(2) {
            let d = seg_dist(p, w[0], w[1]).0;
            if d < best.0 {
                best = (d, Some(s.a));
            }
        }
    }
    best.1.map(|n| u.find(n))
}

/// Loose street ends: drivable nodes with one arm, away from gates, turning circles,
/// squares and other streets.
pub fn loose_ends(inp: &Input, idx: &EdgeIndex, deg: &[u32], out: &mut Out) {
    let mut seen = vec![false; inp.node_count];
    for s in inp.segs.iter().filter(|s| accepts(s, Filter::Drivable)) {
        if s.count < 2 {
            continue;
        }
        for (node, p) in [
            (s.a, inp.pts[s.start]),
            (s.b, inp.pts[s.start + s.count - 1]),
        ] {
            if node >= deg.len() || deg[node] != 1 || seen[node] {
                continue;
            }
            seen[node] = true;
            let near_anchor = inp
                .anchors
                .iter()
                .any(|a| (a[0] - p[0]).hypot(a[1] - p[1]) < a[2]);
            let at_plaza = inp.plazas.iter().any(|pl| pl.contains(p[0], p[1]));
            if near_anchor || at_plaza || idx.touches_other(inp, [p[0], p[1]], node, 1.0) {
                continue;
            }
            out.add(Kind::LooseEnd, [p[0], p[1]], 0.0, 0.0);
        }
    }
}
