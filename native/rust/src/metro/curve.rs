//! One piece of track between two nodes: three transition curves whose curvature runs
//! continuously from node to node, so position, heading and curvature all match at the
//! ends. Moving a node changes the piece smoothly (Newton on two unknowns).

use crate::alignment::element::Element;
use crate::alignment::fit::wrap;

/// Point of a track: position, heading (rad) and curvature (1/m, positive = left turn).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Node {
    pub x: f64,
    pub z: f64,
    pub h: f64,
    pub k: f64,
}

impl Node {
    pub fn dist(&self, p: [f64; 2]) -> f64 {
        (self.x - p[0]).hypot(self.z - p[1])
    }

    pub fn pos(&self) -> [f64; 2] {
        [self.x, self.z]
    }

    /// The same node seen when the track runs the other way.
    pub fn reversed(&self) -> Self {
        Self {
            h: wrap(self.h + std::f64::consts::PI),
            k: -self.k,
            ..*self
        }
    }
}

/// Gauss-Legendre points and weights on 0..1.
const GAUSS: [(f64, f64); 6] = [
    (0.033_765_242_898_424, 0.085_662_246_189_585),
    (0.169_395_306_766_868, 0.180_380_786_524_069),
    (0.380_690_406_958_402, 0.233_956_967_286_346),
    (0.619_309_593_041_598, 0.233_956_967_286_346),
    (0.830_604_693_233_132, 0.180_380_786_524_069),
    (0.966_234_757_101_576, 0.085_662_246_189_585),
];
/// Largest angle between the chord and a node heading (rad).
const MAX_ANGLE: f64 = 2.6;
const PIECES: usize = 3;

/// Pieces from `a` to `b`; None if the nodes coincide or no reasonable curve exists.
pub fn join(a: &Node, b: &Node) -> Option<Vec<Element>> {
    let (dx, dz) = (b.x - a.x, b.z - a.z);
    let chord = dx.hypot(dz);
    if chord < 0.5 {
        return None;
    }
    let phi = dz.atan2(dx);
    let (t0, t1) = (wrap(a.h - phi), wrap(b.h - phi));
    if t0.abs() > MAX_ANGLE || t1.abs() > MAX_ANGLE {
        return None;
    }
    let unit = Unit {
        h0: t0,
        dh: t1 - t0,
        k0: a.k * chord,
        k3: b.k * chord,
    };
    let (len, k) = unit.solve()?;
    let part = len * chord / PIECES as f64;
    Some(
        (0..PIECES)
            .map(|i| Element::spiral(part, k[i] / chord, k[i + 1] / chord))
            .collect(),
    )
}

/// Largest curvature (1/m) along the pieces; exact, as it changes linearly in each.
pub fn max_curvature(els: &[Element]) -> f64 {
    els.iter()
        .fold(0.0, |m: f64, e| m.max(e.k0.abs()).max(e.k1.abs()))
}

/// The problem scaled to chord length 1 along +x.
struct Unit {
    h0: f64,
    dh: f64,
    k0: f64,
    k3: f64,
}

impl Unit {
    /// Curvatures at the joints for length `len` and difference `d` of the inner two; their
    /// sum follows from the heading change.
    fn knots(&self, len: f64, d: f64) -> [f64; 4] {
        let m = (3.0 * self.dh / len - (self.k0 + self.k3) * 0.5) * 0.5;
        [self.k0, m + d, m - d, self.k3]
    }

    /// Distance of the end from (1, 0).
    fn miss(&self, len: f64, d: f64) -> [f64; 2] {
        let k = self.knots(len, d);
        let w = len / PIECES as f64;
        let mut h = self.h0;
        let (mut x, mut z) = (-1.0, 0.0);
        for i in 0..PIECES {
            for (u, g) in GAUSS {
                let s = u * w;
                let a = h + s * (k[i] + 0.5 * (k[i + 1] - k[i]) * u);
                x += g * w * a.cos();
                z += g * w * a.sin();
            }
            h += w * 0.5 * (k[i] + k[i + 1]);
        }
        [x, z]
    }

    fn solve(&self) -> Option<(f64, [f64; 4])> {
        let (a, b) = (self.h0, self.h0 + self.dh);
        let mut len = 1.0 + (2.0 * a * a - a * b + 2.0 * b * b) / 30.0;
        let mut d = 0.0;
        for _ in 0..30 {
            let e = self.miss(len, d);
            if e[0].abs() + e[1].abs() < 1e-11 {
                break;
            }
            const T: f64 = 1e-6;
            let (l, r) = (self.miss(len + T, d), self.miss(len, d + T));
            let j = [
                (l[0] - e[0]) / T,
                (r[0] - e[0]) / T,
                (l[1] - e[1]) / T,
                (r[1] - e[1]) / T,
            ];
            let det = j[0] * j[3] - j[1] * j[2];
            if det.abs() < 1e-12 {
                return None;
            }
            let dl = (j[3] * e[0] - j[1] * e[1]) / det;
            let dd = (j[0] * e[1] - j[2] * e[0]) / det;
            // Far steps are cut, so the search stays with the plain curve without loops.
            let cut = (0.4 * len / dl.abs()).min(6.0 / dd.abs()).min(1.0);
            len -= dl * cut;
            d -= dd * cut;
        }
        let e = self.miss(len, d);
        let fine = e[0].abs() + e[1].abs() < 1e-8 && (0.9..8.0).contains(&len);
        fine.then(|| (len, self.knots(len, d)))
    }
}
