//! Fits a drawn polyline the way roads are laid out: the polyline is reduced to its
//! turning points (Douglas-Peucker), the legs between them are the straights, and every
//! turning point gets the largest arc tangent to both legs that stays within the
//! tolerance. Too sharp for an arc of [`MIN_R`] m, a turning point stays a kink.
//! Neighboring arcs of the same radius merge, so a drawn curve becomes one arc.

use super::element::{Element, Pose};

/// Spacing (m) of the check points along the polyline (tests, deviation checks).
#[cfg(test)]
pub const DENSE: f64 = 1.0;
/// Smallest arc radius in m; tighter corners stay kinks.
pub const MIN_R: f64 = 1.0;
/// Arcs whose curvatures differ by less than this share merge (relative).
const SAME_K: f64 = 0.02;
/// Straights shorter than this (m) between bends are rounding noise (f32 input) and dropped.
const SHORT: f64 = 1e-3;

#[cfg(test)]
/// Densified copy of `pts` (original vertices kept).
pub fn densify(pts: &[[f64; 2]]) -> Vec<[f64; 2]> {
    let mut out = Vec::with_capacity(pts.len() * 2);
    for w in pts.windows(2) {
        let (a, b) = (w[0], w[1]);
        let n = ((dist(a, b) / DENSE).ceil() as usize).max(1);
        for i in 0..n {
            let f = i as f64 / n as f64;
            out.push([a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f]);
        }
    }
    out.extend(pts.last());
    out
}

fn dist(a: [f64; 2], b: [f64; 2]) -> f64 {
    (b[0] - a[0]).hypot(b[1] - a[1])
}

fn dir(a: [f64; 2], b: [f64; 2]) -> f64 {
    (b[1] - a[1]).atan2(b[0] - a[0])
}

/// Douglas-Peucker: indices of the vertices that keep `pts` within `tol`.
fn simplify(pts: &[[f64; 2]], tol: f64) -> Vec<[f64; 2]> {
    let mut keep = vec![false; pts.len()];
    keep[0] = true;
    keep[pts.len() - 1] = true;
    let mut stack = vec![(0, pts.len() - 1)];
    while let Some((a, b)) = stack.pop() {
        let (mut far, mut at) = (0.0, a);
        for i in a + 1..b {
            let d = off_line(pts[i], pts[a], pts[b]);
            if d > far {
                (far, at) = (d, i);
            }
        }
        if far > tol {
            keep[at] = true;
            stack.push((a, at));
            stack.push((at, b));
        }
    }
    pts.iter()
        .zip(keep)
        .filter(|(_, k)| *k)
        .map(|(p, _)| *p)
        .collect()
}

fn off_line(p: [f64; 2], a: [f64; 2], b: [f64; 2]) -> f64 {
    let (dx, dz) = (b[0] - a[0], b[1] - a[1]);
    let l2 = dx * dx + dz * dz;
    let u = if l2 > 0.0 {
        (((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l2).clamp(0.0, 1.0)
    } else {
        0.0
    };
    (p[0] - a[0] - dx * u).hypot(p[1] - a[1] - dz * u)
}

/// Arc at one turning point: deflection, radius (0 = kink) and tangent length.
#[derive(Clone, Copy)]
struct Bend {
    defl: f64,
    r: f64,
    t: f64,
}

fn bends(v: &[[f64; 2]], tol: f64) -> Vec<Bend> {
    let legs: Vec<f64> = v.windows(2).map(|w| dist(w[0], w[1])).collect();
    let mut out = vec![
        Bend {
            defl: 0.0,
            r: 0.0,
            t: 0.0
        };
        v.len()
    ];
    for i in 1..v.len() - 1 {
        let defl = wrap(dir(v[i], v[i + 1]) - dir(v[i - 1], v[i]));
        let half = (defl.abs() * 0.5).tan();
        // Inner legs are shared with the neighboring bend, the end legs are not.
        let share = |k: usize| {
            if k == 0 || k == legs.len() - 1 {
                1.0
            } else {
                0.5
            }
        };
        let t_max = (legs[i - 1] * share(i - 1)).min(legs[i] * share(i));
        let ext = 1.0 / (defl.abs() * 0.5).cos() - 1.0;
        let mut r = if half > 1e-9 { t_max / half } else { 0.0 };
        if ext > 1e-12 {
            r = r.min(tol / ext);
        }
        let r = if r >= MIN_R && defl.abs() > 1e-6 {
            r
        } else {
            0.0
        };
        out[i] = Bend {
            defl,
            r,
            t: r * half,
        };
    }
    out
}

/// Start pose and elements for `pts` within about `tol` m.
pub fn fit(pts: &[[f64; 2]], tol: f64) -> (Pose, Vec<Element>) {
    let mut drawn = pts.to_vec();
    drawn.dedup_by(|a, b| dist(*a, *b) < 1e-9);
    if drawn.len() < 2 {
        let at = drawn.first().copied().unwrap_or([0.0, 0.0]);
        return (
            Pose {
                x: at[0],
                z: at[1],
                h: 0.0,
            },
            Vec::new(),
        );
    }
    let v = simplify(&drawn, tol * 0.5);
    let b = bends(&v, tol);
    let start = Pose {
        x: v[0][0],
        z: v[0][1],
        h: dir(v[0], v[1]),
    };
    let mut els = Vec::new();
    let mut turn = 0.0;
    for i in 0..v.len() - 1 {
        let len = (dist(v[i], v[i + 1]) - b[i].t - b[i + 1].t).max(0.0);
        if len > SHORT || turn != 0.0 {
            els.push(Element {
                turn,
                ..Element::line(len)
            });
            turn = 0.0;
        }
        let nb = b[i + 1];
        if nb.r > 0.0 {
            els.push(Element::arc(nb.r * nb.defl.abs(), nb.defl.signum() / nb.r));
        } else {
            turn = nb.defl;
        }
    }
    (start, merge(els))
}

/// Joins neighboring arcs of (nearly) the same curvature and drops empty straights.
fn merge(els: Vec<Element>) -> Vec<Element> {
    let mut out: Vec<Element> = Vec::with_capacity(els.len());
    for e in els {
        if e.len <= 1e-6 && e.turn == 0.0 {
            continue;
        }
        if let Some(last) = out.last_mut()
            && e.turn == 0.0
            && e.k0 == e.k1
            && last.k0 == last.k1
            && last.k0 != 0.0
            && ((e.k0 - last.k0) / last.k0).abs() < SAME_K
        {
            let total = last.len + e.len;
            let k = (last.k0 * last.len + e.k0 * e.len) / total;
            *last = Element {
                turn: last.turn,
                len: total,
                k0: k,
                k1: k,
            };
            continue;
        }
        out.push(e);
    }
    out
}

/// Angle into (-π, π].
pub fn wrap(a: f64) -> f64 {
    let t = std::f64::consts::TAU;
    let mut a = a % t;
    if a > std::f64::consts::PI {
        a -= t;
    } else if a <= -std::f64::consts::PI {
        a += t;
    }
    a
}
