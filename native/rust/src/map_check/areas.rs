//! Area rules over the whole map: player starts inside a no-go area, zones without a street
//! and zones that overlap each other. Polygons are lists of xz points (closed implicitly).

use super::index::{EdgeIndex, Filter};
use super::input::{DRIVABLE, Input, Kind, Out};

/// A zone is connected if a drivable street lies inside it or within this distance of its edge.
pub const ZONE_REACH: f32 = 25.0;
/// Corners are tested this far inside their polygon (m), so touching zones don't overlap.
const INSET: f32 = 0.1;
/// Sampling step along a zone edge in m.
const EDGE_STEP: f32 = 10.0;

pub type Poly = Vec<[f32; 2]>;

/// true if `p` lies inside `poly` (even-odd rule).
pub fn contains(poly: &[[f32; 2]], p: [f32; 2]) -> bool {
    let mut inside = false;
    let n = poly.len();
    let mut j = n.wrapping_sub(1);
    for i in 0..n {
        let (a, b) = (poly[i], poly[j]);
        if (a[1] > p[1]) != (b[1] > p[1]) {
            let x = (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0];
            if p[0] < x {
                inside = !inside;
            }
        }
        j = i;
    }
    inside
}

/// Bounding box (x0, z0, x1, z1).
fn bbox(poly: &[[f32; 2]]) -> [f32; 4] {
    let mut b = [f32::MAX, f32::MAX, f32::MIN, f32::MIN];
    for p in poly {
        b = [
            b[0].min(p[0]),
            b[1].min(p[1]),
            b[2].max(p[0]),
            b[3].max(p[1]),
        ];
    }
    b
}

fn boxes_meet(a: &[f32; 4], b: &[f32; 4], pad: f32) -> bool {
    a[0] - pad <= b[2] && b[0] - pad <= a[2] && a[1] - pad <= b[3] && b[1] - pad <= a[3]
}

/// Crossing point of the open segments p-q and r-s, if they cross properly.
fn cross(p: [f32; 2], q: [f32; 2], r: [f32; 2], s: [f32; 2]) -> Option<[f32; 2]> {
    let d = (q[0] - p[0]) * (s[1] - r[1]) - (q[1] - p[1]) * (s[0] - r[0]);
    if d.abs() < 1e-9 {
        return None;
    }
    let t = ((r[0] - p[0]) * (s[1] - r[1]) - (r[1] - p[1]) * (s[0] - r[0])) / d;
    let u = ((r[0] - p[0]) * (q[1] - p[1]) - (r[1] - p[1]) * (q[0] - p[0])) / d;
    let eps = 1e-4;
    if t > eps && t < 1.0 - eps && u > eps && u < 1.0 - eps {
        Some([p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t])
    } else {
        None
    }
}

/// A point where `a` and `b` overlap (edges cross or one holds a corner of the other).
pub fn overlap(a: &[[f32; 2]], b: &[[f32; 2]]) -> Option<[f32; 2]> {
    for i in 0..a.len() {
        let (p, q) = (a[i], a[(i + 1) % a.len()]);
        for k in 0..b.len() {
            if let Some(x) = cross(p, q, b[k], b[(k + 1) % b.len()]) {
                return Some(x);
            }
        }
    }
    // Corners pulled a little towards their centre, so shared edges don't count.
    let inner = |outer: &[[f32; 2]], inner: &[[f32; 2]]| {
        let c = centre(inner);
        inner
            .iter()
            .map(|p| {
                let (dx, dz) = (c[0] - p[0], c[1] - p[1]);
                let l = (dx * dx + dz * dz).sqrt().max(1e-6);
                let k = INSET.min(l * 0.5) / l;
                [p[0] + dx * k, p[1] + dz * k]
            })
            .find(|p| contains(outer, *p))
    };
    inner(a, b).or_else(|| inner(b, a))
}

/// Every player start inside a no-go area.
pub fn starts(inp: &Input, out: &mut Out) {
    for s in &inp.starts {
        if inp.blocked.iter().any(|poly| contains(poly, *s)) {
            out.add(Kind::StartBlocked, *s, 0.0, 0.0);
        }
    }
}

/// Zones with no drivable street inside or near their edge.
pub fn zone_streets(inp: &Input, idx: &EdgeIndex, out: &mut Out) {
    for poly in &inp.zones {
        if poly.len() < 3 || connected(inp, idx, poly) {
            continue;
        }
        let c = centre(poly);
        out.add(Kind::ZoneNoStreet, c, 0.0, ZONE_REACH);
    }
}

fn connected(inp: &Input, idx: &EdgeIndex, poly: &[[f32; 2]]) -> bool {
    let b = bbox(poly);
    let inside = inp.segs.iter().filter(|s| s.has(DRIVABLE)).any(|s| {
        inp.line(s).iter().any(|p| {
            p[0] >= b[0]
                && p[0] <= b[2]
                && p[1] >= b[1]
                && p[1] <= b[3]
                && contains(poly, [p[0], p[1]])
        })
    });
    if inside {
        return true;
    }
    for i in 0..poly.len() {
        let (p, q) = (poly[i], poly[(i + 1) % poly.len()]);
        let len = ((q[0] - p[0]).powi(2) + (q[1] - p[1]).powi(2)).sqrt();
        let steps = (len / EDGE_STEP).ceil().max(1.0) as usize;
        for k in 0..steps {
            let t = k as f32 / steps as f32;
            let at = [p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t];
            if idx
                .nearest(inp, at, ZONE_REACH, Filter::Drivable)
                .is_finite()
            {
                return true;
            }
        }
    }
    false
}

/// Pairs of zones that overlap; reported once per pair at an overlap point.
pub fn zone_overlaps(inp: &Input, out: &mut Out) {
    let boxes: Vec<[f32; 4]> = inp.zones.iter().map(|p| bbox(p)).collect();
    for i in 0..inp.zones.len() {
        for k in i + 1..inp.zones.len() {
            if inp.zones[i].len() < 3 || inp.zones[k].len() < 3 {
                continue;
            }
            if !boxes_meet(&boxes[i], &boxes[k], 0.0) {
                continue;
            }
            if let Some(p) = overlap(&inp.zones[i], &inp.zones[k]) {
                out.add(Kind::ZonesOverlap, p, i as f32, k as f32);
            }
        }
    }
}

fn centre(poly: &[[f32; 2]]) -> [f32; 2] {
    let n = poly.len().max(1) as f32;
    let s = poly
        .iter()
        .fold([0.0, 0.0], |a, p| [a[0] + p[0], a[1] + p[1]]);
    [s[0] / n, s[1] / n]
}

/// Polygons from flat xz floats and per-polygon point counts.
pub fn unpack(flat: &[f32], counts: &[i32]) -> Vec<Poly> {
    let mut out = Vec::with_capacity(counts.len());
    let mut at = 0usize;
    for c in counts {
        let n = (*c).max(0) as usize;
        if at + n * 2 > flat.len() {
            break;
        }
        out.push(
            (0..n)
                .map(|i| [flat[at + i * 2], flat[at + i * 2 + 1]])
                .collect(),
        );
        at += n * 2;
    }
    out
}
