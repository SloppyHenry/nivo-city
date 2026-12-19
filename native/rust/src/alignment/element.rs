//! Alignment elements: straights, circular arcs and transition curves (clothoids), all
//! described by a curvature that changes linearly along the element.

/// Position (x, z) and heading (radians, 0 = +x, counterclockwise toward +z).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Pose {
    pub x: f64,
    pub z: f64,
    pub h: f64,
}

/// One element. `turn` is a heading jump at its start (a kink of a drawn polyline, 0 on a
/// smooth alignment); curvature runs linearly from `k0` to `k1` over `len` (1/m, positive
/// = left turn). Straight: k0 = k1 = 0; arc: k0 = k1 ≠ 0; transition curve: k0 ≠ k1.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Element {
    pub turn: f64,
    pub len: f64,
    pub k0: f64,
    pub k1: f64,
}

/// Longest integration step for transition curves in m.
const STEP: f64 = 0.5;

impl Element {
    pub fn line(len: f64) -> Self {
        Self {
            turn: 0.0,
            len,
            k0: 0.0,
            k1: 0.0,
        }
    }

    pub fn arc(len: f64, k: f64) -> Self {
        Self {
            turn: 0.0,
            len,
            k0: k,
            k1: k,
        }
    }

    pub fn spiral(len: f64, k0: f64, k1: f64) -> Self {
        Self {
            turn: 0.0,
            len,
            k0,
            k1,
        }
    }

    /// Curvature at distance `s` from the start.
    pub fn k_at(&self, s: f64) -> f64 {
        if self.len <= 0.0 {
            return self.k1;
        }
        self.k0 + (self.k1 - self.k0) * (s / self.len)
    }

    /// Heading change from the start (after `turn`) to distance `s`.
    pub fn dh(&self, s: f64) -> f64 {
        let dk = if self.len > 0.0 {
            (self.k1 - self.k0) / self.len
        } else {
            0.0
        };
        self.k0 * s + 0.5 * dk * s * s
    }

    /// Pose at distance `s` (0..=len) when the element starts at `p` (before `turn`).
    pub fn at(&self, p: Pose, s: f64) -> Pose {
        let h0 = p.h + self.turn;
        let s = s.clamp(0.0, self.len.max(0.0));
        if (self.k1 - self.k0).abs() < 1e-12 {
            return arc_at(p.x, p.z, h0, self.k0, s);
        }
        // Simpson's rule on the heading, exact enough for road and rail clothoids.
        let n = ((s / STEP).ceil() as usize).max(1) * 2;
        let w = s / n as f64;
        let (mut cx, mut cz) = (0.0, 0.0);
        for i in 0..=n {
            let f = if i == 0 || i == n {
                1.0
            } else if i % 2 == 1 {
                4.0
            } else {
                2.0
            };
            let h = h0 + self.dh(w * i as f64);
            cx += f * h.cos();
            cz += f * h.sin();
        }
        Pose {
            x: p.x + cx * w / 3.0,
            z: p.z + cz * w / 3.0,
            h: h0 + self.dh(s),
        }
    }
}

/// Closed form for straights and arcs.
fn arc_at(x: f64, z: f64, h: f64, k: f64, s: f64) -> Pose {
    if k.abs() < 1e-12 {
        return Pose {
            x: x + h.cos() * s,
            z: z + h.sin() * s,
            h,
        };
    }
    let h1 = h + k * s;
    Pose {
        x: x + (h1.sin() - h.sin()) / k,
        z: z - (h1.cos() - h.cos()) / k,
        h: h1,
    }
}

/// Points along the elements from `start`, at most `step` m apart; element ends are
/// always included (exact joints for meshing and for rails).
pub fn sample(start: Pose, els: &[Element], step: f64) -> Vec<Pose> {
    let step = step.max(0.01);
    let mut out = vec![start];
    let mut p = start;
    for e in els {
        let n = ((e.len / step).ceil() as usize).max(1);
        // Arcs: chord error grows with curvature, so tighter arcs get more points.
        let k = e.k0.abs().max(e.k1.abs());
        let n = n.max((e.len * k / 0.1).ceil() as usize);
        for i in 1..=n {
            out.push(e.at(p, e.len * i as f64 / n as f64));
        }
        p = e.at(p, e.len);
    }
    out
}

/// End pose after all elements.
pub fn end(start: Pose, els: &[Element]) -> Pose {
    els.iter().fold(start, |p, e| e.at(p, e.len))
}

/// Total length.
pub fn length(els: &[Element]) -> f64 {
    els.iter().map(|e| e.len).sum()
}
