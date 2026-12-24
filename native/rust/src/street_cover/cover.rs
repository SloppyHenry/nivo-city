//! Pure part of the street cover: triangles in cells, polygon overlap and point tests.

use std::collections::HashMap;

pub type P = [f32; 2];

/// Edge of the index cells (m).
const CELL: f32 = 8.0;
/// Triangles this far (m) below the asked height are another level (tunnels). Everything at
/// the height or above it blocks: nothing may stand under the edge of a bridge.
const BELOW: f32 = 2.5;

/// Surface kinds: roadway, sidewalk (with kerb), planted median, square paving.
pub const LAYERS: usize = 4;

struct Tri {
    p: [P; 3],
    y: [f32; 3],
    layer: u8,
}

#[derive(Default)]
pub struct Cover {
    tris: Vec<Tri>,
    cells: HashMap<(i32, i32), Vec<u32>>,
}

fn cell(v: f32) -> i32 {
    (v / CELL).floor() as i32
}

/// Twice the signed area of a triangle.
fn turn(a: P, b: P, c: P) -> f32 {
    (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
}

pub fn area(poly: &[P]) -> f32 {
    let Some(&o) = poly.first() else { return 0.0 };
    // Relative to the first corner: exact enough far away from the map center.
    poly.windows(2).map(|w| turn(o, w[0], w[1])).sum::<f32>() * 0.5
}

/// The part of `poly` inside the counter-clockwise triangle `t` (Sutherland-Hodgman). The
/// area is right for concave polygons too: bridges between parts have no area.
fn clip(poly: &[P], t: &[P; 3]) -> Vec<P> {
    let mut out = poly.to_vec();
    for k in 0..3 {
        let (a, b) = (t[k], t[(k + 1) % 3]);
        let src = std::mem::take(&mut out);
        for i in 0..src.len() {
            let (p, q) = (src[i], src[(i + 1) % src.len()]);
            let (dp, dq) = (turn(a, b, p), turn(a, b, q));
            if dp >= 0.0 {
                out.push(p);
            }
            if (dp >= 0.0) != (dq >= 0.0) {
                let f = dp / (dp - dq);
                out.push([p[0] + (q[0] - p[0]) * f, p[1] + (q[1] - p[1]) * f]);
            }
        }
    }
    out
}

fn bounds(poly: &[P]) -> (P, P) {
    let mut lo = [f32::INFINITY; 2];
    let mut hi = [f32::NEG_INFINITY; 2];
    for p in poly {
        for k in 0..2 {
            lo[k] = lo[k].min(p[k]);
            hi[k] = hi[k].max(p[k]);
        }
    }
    (lo, hi)
}

impl Cover {
    pub fn add(&mut self, layer: u8, mut p: [P; 3], mut y: [f32; 3]) {
        let t = turn(p[0], p[1], p[2]);
        if t.abs() < 1e-6 || layer as usize >= LAYERS {
            return;
        }
        if t < 0.0 {
            p.swap(1, 2);
            y.swap(1, 2);
        }
        let id = self.tris.len() as u32;
        let (lo, hi) = bounds(&p);
        for x in cell(lo[0])..=cell(hi[0]) {
            for z in cell(lo[1])..=cell(hi[1]) {
                self.cells.entry((x, z)).or_default().push(id);
            }
        }
        self.tris.push(Tri { p, y, layer });
    }

    pub fn len(&self) -> usize {
        self.tris.len()
    }

    /// Area (m²) of `poly` standing at height `y` that lies on `layer`.
    pub fn overlap(&self, layer: u8, poly: &[P], y: f32) -> f32 {
        if poly.len() < 3 {
            return 0.0;
        }
        let (lo, hi) = bounds(poly);
        let mut ids: Vec<u32> = Vec::new();
        for x in cell(lo[0])..=cell(hi[0]) {
            for z in cell(lo[1])..=cell(hi[1]) {
                if let Some(c) = self.cells.get(&(x, z)) {
                    ids.extend(c.iter().filter(|&&i| self.tris[i as usize].layer == layer));
                }
            }
        }
        ids.sort_unstable();
        ids.dedup();
        ids.iter()
            .map(|&i| &self.tris[i as usize])
            .filter(|t| t.y.iter().copied().fold(f32::NEG_INFINITY, f32::max) > y - BELOW)
            .map(|t| area(&clip(poly, &t.p)).abs())
            .sum()
    }

    /// Topmost height of `layer` at `p` that is not another level below `y`.
    pub fn height(&self, layer: u8, p: P, y: f32) -> Option<f32> {
        let ids = self.cells.get(&(cell(p[0]), cell(p[1])))?;
        let mut best: Option<f32> = None;
        for t in ids.iter().map(|&i| &self.tris[i as usize]) {
            if t.layer != layer {
                continue;
            }
            let w = [
                turn(t.p[1], t.p[2], p),
                turn(t.p[2], t.p[0], p),
                turn(t.p[0], t.p[1], p),
            ];
            if w.iter().any(|v| *v < -1e-4) {
                continue;
            }
            let h = (w[0] * t.y[0] + w[1] * t.y[1] + w[2] * t.y[2]) / (w[0] + w[1] + w[2]);
            if h > y - BELOW && best.is_none_or(|b| h > b) {
                best = Some(h);
            }
        }
        best
    }

    /// Does a round thing (trunk, post) of radius `r` at `p` touch `layer`?
    pub fn touches(&self, layer: u8, p: P, r: f32, y: f32) -> bool {
        let r = r.max(0.01);
        let ring: Vec<P> = (0..8)
            .map(|k| {
                let a = std::f32::consts::TAU * k as f32 / 8.0;
                [p[0] + a.cos() * r, p[1] + a.sin() * r]
            })
            .collect();
        self.overlap(layer, &ring, y) > r * r * 0.02
    }
}
