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

/// Heights of one offset row; folded runs (equal points) share their mean height.
fn row_heights(st: &[Station], pts: &[[f64; 2]], knot: Knot) -> Vec<f64> {
    let mut ys: Vec<f64> = st.iter().map(|s| s.y + knot.lift * s.s).collect();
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
    ys
}

/// Sweeps `profile` along `st` (open chain). Knots with equal `d` give vertical faces
/// that look towards the roadway.
pub fn sweep(st: &[Station], profile: &[Knot], out: &mut Layers) {
    if st.len() < 2 || profile.len() < 2 {
        return;
    }
    let last = profile.len() - 1;
    // Effective distance of knot `k` at every station.
    let dist = |k: usize| -> Vec<f64> {
        st.iter()
            .map(|s| profile[k].d * s.s + if k == last { s.w } else { 0.0 })
            .collect()
    };
    let rows: Vec<Vec<[f64; 2]>> = (0..profile.len()).map(|k| offset(st, &dist(k))).collect();
    let ys: Vec<Vec<f64>> = (0..profile.len())
        .map(|k| row_heights(st, &rows[k], profile[k]))
        .collect();
    for k in 0..last {
        let (p, q) = (&rows[k], &rows[k + 1]);
        let (yp, yq) = (&ys[k], &ys[k + 1]);
        let face = (profile[k].d - profile[k + 1].d).abs() < 1e-9 && k + 1 != last;
        for i in 0..st.len() - 1 {
            let a = [p[i][0], yp[i], p[i][1]];
            let b = [p[i + 1][0], yp[i + 1], p[i + 1][1]];
            let c = [q[i + 1][0], yq[i + 1], q[i + 1][1]];
            let d = [q[i][0], yq[i], q[i][1]];
            let want = if face {
                let n = [st[i].n[0] + st[i + 1].n[0], st[i].n[1] + st[i + 1].n[1]];
                [-n[0], 0.0, -n[1]]
            } else {
                [0.0, 1.0, 0.0]
            };
            push(&mut out.tris[profile[k].layer], a, b, c, want);
            push(&mut out.tris[profile[k].layer], a, c, d, want);
        }
    }
    wedges(
        st,
        &rows[last],
        &ys[last],
        &mut out.tris[profile[last - 1].layer],
    );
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
