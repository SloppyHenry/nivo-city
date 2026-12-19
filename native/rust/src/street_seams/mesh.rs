//! Triangle store of the street surfaces with a uniform xz grid for point queries.

use std::collections::HashMap;

/// Grid cell edge in m.
const CELL: f64 = 4.0;
/// Points this close outside a triangle still count as on it (float rounding on edges).
const EDGE_EPS: f64 = 1e-5;
/// Triangles with less xz area than this count as vertical (curb faces).
pub const FLAT_EPS: f64 = 1e-6;

/// One triangle in world space with its layer.
#[derive(Clone, Copy, Debug)]
pub struct Tri {
    pub p: [[f64; 3]; 3],
    pub layer: usize,
}

impl Tri {
    /// Signed doubled xz area.
    pub fn area2_xz(&self) -> f64 {
        let [a, b, c] = self.p;
        (b[0] - a[0]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[0] - a[0])
    }

    pub fn is_flat(&self) -> bool {
        self.area2_xz().abs() > FLAT_EPS
    }

    /// Barycentric height at (x, z) if the point lies inside (with tolerance `eps` in m).
    pub fn height_at(&self, x: f64, z: f64, eps: f64) -> Option<f64> {
        let d = self.area2_xz();
        if d.abs() <= FLAT_EPS {
            return None;
        }
        let [a, b, c] = self.p;
        let w0 = ((b[0] - x) * (c[2] - z) - (b[2] - z) * (c[0] - x)) / d;
        let w1 = ((c[0] - x) * (a[2] - z) - (c[2] - z) * (a[0] - x)) / d;
        let w2 = 1.0 - w0 - w1;
        // Tolerance in barycentric units: eps relative to the triangle's size.
        let size = d.abs().sqrt().max(1e-6);
        let t = -eps / size;
        if w0 < t || w1 < t || w2 < t {
            return None;
        }
        Some(w0 * a[1] + w1 * b[1] + w2 * c[1])
    }

    pub fn bbox(&self) -> [f64; 4] {
        let xs = [self.p[0][0], self.p[1][0], self.p[2][0]];
        let zs = [self.p[0][2], self.p[1][2], self.p[2][2]];
        [
            xs.iter().cloned().fold(f64::INFINITY, f64::min),
            zs.iter().cloned().fold(f64::INFINITY, f64::min),
            xs.iter().cloned().fold(f64::NEG_INFINITY, f64::max),
            zs.iter().cloned().fold(f64::NEG_INFINITY, f64::max),
        ]
    }

    /// 3D area.
    pub fn area3(&self) -> f64 {
        let [a, b, c] = self.p;
        let u = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
        let v = [c[0] - a[0], c[1] - a[1], c[2] - a[2]];
        let n = [
            u[1] * v[2] - u[2] * v[1],
            u[2] * v[0] - u[0] * v[2],
            u[0] * v[1] - u[1] * v[0],
        ];
        0.5 * (n[0] * n[0] + n[1] * n[1] + n[2] * n[2]).sqrt()
    }
}

/// All triangles plus the grid.
#[derive(Default)]
pub struct Mesh {
    pub tris: Vec<Tri>,
    cells: HashMap<(i64, i64), Vec<u32>>,
}

fn key(v: f64) -> i64 {
    (v / CELL).floor() as i64
}

impl Mesh {
    pub fn add(&mut self, tri: Tri) {
        let id = self.tris.len() as u32;
        let [x0, z0, x1, z1] = tri.bbox();
        for cx in key(x0)..=key(x1) {
            for cz in key(z0)..=key(z1) {
                self.cells.entry((cx, cz)).or_default().push(id);
            }
        }
        self.tris.push(tri);
    }

    /// Triangle ids whose cell contains (x, z).
    pub fn near(&self, x: f64, z: f64) -> &[u32] {
        self.cells
            .get(&(key(x), key(z)))
            .map(|v| v.as_slice())
            .unwrap_or(&[])
    }

    /// Ids of triangles whose bbox cells meet the bbox (may repeat).
    pub fn near_box(&self, b: [f64; 4], out: &mut Vec<u32>) {
        out.clear();
        for cx in key(b[0])..=key(b[2]) {
            for cz in key(b[1])..=key(b[3]) {
                if let Some(v) = self.cells.get(&(cx, cz)) {
                    out.extend_from_slice(v);
                }
            }
        }
        out.sort_unstable();
        out.dedup();
    }

    /// Is (x, z) covered by a flat triangle (any layer, or only `layer`)?
    pub fn covered(&self, x: f64, z: f64, layer: Option<usize>, skip: Option<u32>) -> bool {
        self.near(x, z).iter().any(|&id| {
            let t = &self.tris[id as usize];
            Some(id) != skip
                && layer.is_none_or(|l| l == t.layer)
                && t.height_at(x, z, EDGE_EPS).is_some()
        })
    }

    /// First flat triangle (other than `skip`) covering (x, z).
    pub fn cover_id(&self, x: f64, z: f64, skip: u32) -> Option<u32> {
        self.near(x, z)
            .iter()
            .copied()
            .find(|&id| id != skip && self.tris[id as usize].height_at(x, z, 0.0).is_some())
    }

    /// Unit direction (xz) of the edge of triangle `id` nearest to (x, z).
    pub fn edge_dir_near(&self, id: u32, x: f64, z: f64) -> (f64, f64) {
        let t = &self.tris[id as usize];
        let mut best = (f64::INFINITY, (1.0, 0.0));
        for k in 0..3 {
            let (a, b) = (t.p[k], t.p[(k + 1) % 3]);
            let (dx, dz) = (b[0] - a[0], b[2] - a[2]);
            let l2 = dx * dx + dz * dz;
            if l2 < 1e-12 {
                continue;
            }
            let u = (((x - a[0]) * dx + (z - a[2]) * dz) / l2).clamp(0.0, 1.0);
            let d = (x - a[0] - dx * u).powi(2) + (z - a[2] - dz * u).powi(2);
            if d < best.0 {
                let l = l2.sqrt();
                best = (d, (dx / l, dz / l));
            }
        }
        best.1
    }

    /// Smallest |y - h| over flat triangles of `layer` covering (x, z).
    pub fn step_to(&self, x: f64, z: f64, y: f64, layer: usize, skip: u32) -> Option<f64> {
        let mut best: Option<f64> = None;
        for &id in self.near(x, z) {
            let t = &self.tris[id as usize];
            if id == skip || t.layer != layer {
                continue;
            }
            if let Some(h) = t.height_at(x, z, 0.0) {
                let d = (h - y).abs();
                best = Some(best.map_or(d, |b: f64| b.min(d)));
            }
        }
        best
    }
}
