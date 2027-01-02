//! Sweeps a cross-section profile along a station chain into triangle layers.

use super::offset::{Station, offset};

/// One knot of the profile: lateral distance from the roadway edge, lift above the
/// base height, layer of the piece from this knot to the next.
#[derive(Clone, Copy, Debug)]
pub struct Knot {
    pub d: f64,
    pub lift: f64,
    pub layer: usize,
}

/// Triangles per layer (0 asphalt, 1 curb, 2 sidewalk), unindexed corners.
#[derive(Default, Debug)]
pub struct Layers {
    pub tris: [Vec<[[f64; 3]; 3]>; 3],
}

/// Triangles below this 3D area are dropped (folded wedge stations).
const MIN_AREA: f64 = 1e-6;

/// The outer strip of a sidewalk that runs down to the ground behind it: width (m) and largest
/// share of the sidewalk, so people in the middle still walk on the level part.
pub const RAMP: f64 = 1.0;
const RAMP_SHARE: f64 = 0.4;
/// Sidewalks narrower than this (m) go down less, so the strip never gets steep.
const RAMP_WALK: f64 = 0.5;

/// Width of the strip of a sidewalk `w` m wide.
fn ramp(w: f64) -> f64 {
    RAMP.min(w * RAMP_SHARE)
}

fn cross(a: [f64; 3], b: [f64; 3]) -> [f64; 3] {
    [
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    ]
}

fn sub(a: [f64; 3], b: [f64; 3]) -> [f64; 3] {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}

/// Adds a triangle facing `want` (Godot front face: cross(b-a, c-a) points away from
/// the viewer), unless it is degenerate.
pub fn push(out: &mut Vec<[[f64; 3]; 3]>, a: [f64; 3], b: [f64; 3], c: [f64; 3], want: [f64; 3]) {
    let n = cross(sub(b, a), sub(c, a));
    let area = 0.5 * (n[0] * n[0] + n[1] * n[1] + n[2] * n[2]).sqrt();
    if area < MIN_AREA {
        return;
    }
    if n[0] * want[0] + n[1] * want[1] + n[2] * want[2] > 0.0 {
        out.push([a, c, b]);
    } else {
        out.push([a, b, c]);
    }
}

/// Acute land wedges between two sidewalks are paved until they are this wide (m).
pub const WEDGE_WIDTH: f64 = 1.5;
/// Only wedges sharper than this get paved (degrees).
const WEDGE_MAX_DEG: f64 = 80.0;

fn same(a: [f64; 2], b: [f64; 2]) -> bool {
    (a[0] - b[0]).powi(2) + (a[1] - b[1]).powi(2) < 1e-12
}

/// Folded runs (equal points) of one offset row share their mean height.
fn level_folds(pts: &[[f64; 2]], ys: &mut [f64]) {
    let mut i = 0;
    while i < pts.len() {
        let mut j = i;
        while j + 1 < pts.len() && same(pts[j + 1], pts[i]) {
            j += 1;
        }
        if j > i {
            let mean = ys[i..=j].iter().sum::<f64>() / (j - i + 1) as f64;
            ys[i..=j].iter_mut().for_each(|y| *y = mean);
        }
        i = j + 1;
    }
}

/// One line along the whole sweep.
struct Row {
    pts: Vec<[f64; 2]>,
    ys: Vec<f64>,
    /// Layer of the piece to the next row, and whether that piece stands upright.
    layer: usize,
    face: bool,
}

/// The knots of `profile` as rows, with one more where the outer strip starts to go down.
fn rows(st: &[Station], profile: &[Knot]) -> Vec<Row> {
    let last = profile.len() - 1;
    let row = |k: usize, d: &dyn Fn(&Station) -> f64, drop: &dyn Fn(&Station) -> f64| {
        let knot = profile[k];
        let dist: Vec<f64> = st.iter().map(|s| knot.d * s.s + d(s)).collect();
        let pts = offset(st, &dist);
        let mut ys: Vec<f64> = st.iter().map(|s| s.y + knot.lift * s.s - drop(s)).collect();
        level_folds(&pts, &mut ys);
        let face = k + 1 < last && (knot.d - profile[k + 1].d).abs() < 1e-9;
        Row {
            pts,
            ys,
            layer: knot.layer,
            face,
        }
    };
    let mut out: Vec<Row> = (0..last).map(|k| row(k, &|_| 0.0, &|_| 0.0)).collect();
    let rim = row(last, &|s| s.w, &|s| {
        s.fall * (s.w / RAMP_WALK).clamp(0.0, 1.0)
    });
    out.push(brink(st, profile, &out[last - 1], &rim));
    out.push(rim);
    out
}

/// The line where the strip starts to go down. It lies on the ribs from the curb `top` to the
/// `rim`, so the sidewalk covers the same ground with and without the strip, at folds too.
fn brink(st: &[Station], profile: &[Knot], top: &Row, rim: &Row) -> Row {
    let (first, end) = (profile[profile.len() - 2], profile[profile.len() - 1]);
    let mut pts = Vec::with_capacity(st.len());
    for (i, s) in st.iter().enumerate() {
        let wide = (end.d - first.d) * s.s + s.w;
        let t = if wide > 1e-9 {
            1.0 - (ramp(s.w) / wide).min(1.0)
        } else {
            1.0
        };
        let (a, b) = (top.pts[i], rim.pts[i]);
        pts.push([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]);
    }
    let mut ys: Vec<f64> = st.iter().map(|s| s.y + end.lift * s.s).collect();
    level_folds(&pts, &mut ys);
    Row {
        pts,
        ys,
        layer: first.layer,
        face: false,
    }
}

/// Sweeps `profile` along `st` (open chain). Knots with equal `d` give vertical faces
/// that look towards the roadway.
pub fn sweep(st: &[Station], profile: &[Knot], out: &mut Layers) {
    if st.len() < 2 || profile.len() < 2 {
        return;
    }
    let rows = rows(st, profile);
    for pair in rows.windows(2) {
        let (p, q) = (&pair[0], &pair[1]);
        for i in 0..st.len() - 1 {
            let at = |r: &Row, i: usize| [r.pts[i][0], r.ys[i], r.pts[i][1]];
            let (a, b, c, d) = (at(p, i), at(p, i + 1), at(q, i + 1), at(q, i));
            let want = if p.face {
                let n = [st[i].n[0] + st[i + 1].n[0], st[i].n[1] + st[i + 1].n[1]];
                [-n[0], 0.0, -n[1]]
            } else {
                [0.0, 1.0, 0.0]
            };
            push(&mut out.tris[p.layer], a, b, c, want);
            push(&mut out.tris[p.layer], a, c, d, want);
        }
    }
    let rim = &rows[rows.len() - 1];
    let layer = profile[profile.len() - 2].layer;
    wedges(st, &rim.pts, &rim.ys, &mut out.tris[layer]);
}

/// Paves the tip of acute land wedges at folded outer corners: the triangle from the
/// fold point along both outer lines until the wedge is [`WEDGE_WIDTH`] wide.
/// Only where the full profile stands (no blend towards an arm without sidewalk).
fn wedges(st: &[Station], pts: &[[f64; 2]], ys: &[f64], out: &mut Vec<[[f64; 3]; 3]>) {
    let mut i = 1;
    while i + 1 < pts.len() {
        let mut j = i;
        while j + 1 < pts.len() && same(pts[j + 1], pts[i]) {
            j += 1;
        }
        let hi = (j + 1).min(pts.len() - 1);
        let full = st[i - 1..=hi].iter().all(|s| s.s > 0.999);
        if full && j > i && j + 1 < pts.len() && !same(pts[i - 1], pts[i]) {
            wedge(
                pts[i],
                ys[i],
                (pts[i - 1], ys[i - 1]),
                (pts[j + 1], ys[j + 1]),
                out,
            );
        }
        i = j + 1;
    }
}

fn wedge(
    q: [f64; 2],
    yq: f64,
    a: ([f64; 2], f64),
    b: ([f64; 2], f64),
    out: &mut Vec<[[f64; 3]; 3]>,
) {
    let (ua, la) = unit(q, a.0);
    let (ub, lb) = unit(q, b.0);
    let cos = ua[0] * ub[0] + ua[1] * ub[1];
    let ang = cos.clamp(-1.0, 1.0).acos();
    if la < 1e-6 || lb < 1e-6 || ang < 1e-3 || ang.to_degrees() > WEDGE_MAX_DEG {
        return;
    }
    let len = (WEDGE_WIDTH / (2.0 * (ang * 0.5).sin())).min(la).min(lb);
    let pa = [
        q[0] + ua[0] * len,
        yq + (a.1 - yq) * len / la,
        q[1] + ua[1] * len,
    ];
    let pb = [
        q[0] + ub[0] * len,
        yq + (b.1 - yq) * len / lb,
        q[1] + ub[1] * len,
    ];
    push(out, [q[0], yq, q[1]], pa, pb, [0.0, 1.0, 0.0]);
}

fn unit(from: [f64; 2], to: [f64; 2]) -> ([f64; 2], f64) {
    let d = [to[0] - from[0], to[1] - from[1]];
    let l = (d[0] * d[0] + d[1] * d[1]).sqrt();
    if l < 1e-12 {
        ([0.0, 0.0], 0.0)
    } else {
        ([d[0] / l, d[1] / l], l)
    }
}
