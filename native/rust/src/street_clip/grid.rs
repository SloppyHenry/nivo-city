//! Spatial hash over triangles (8 m cells), same order as GDScript.

use std::collections::HashMap;

use super::geometry::Tri2;

/// Cell size of the spatial hash in m.
const CELL: f64 = 8.0;

#[derive(Default)]
pub struct Grid {
    cells: HashMap<(i64, i64), Vec<usize>>,
}

impl Grid {
    /// Registers triangle number `id` in every cell it touches.
    pub fn insert(&mut self, id: usize, tri: &Tri2) {
        for key in keys(tri) {
            self.cells.entry(key).or_default().push(id);
        }
    }

    /// Candidates without duplicates, in insertion order (like a GDScript
    /// dictionary); the order decides the clipping sequence.
    pub fn candidates(&self, tri: &Tri2, seen: &mut [bool], out: &mut Vec<usize>) {
        out.clear();
        for key in keys(tri) {
            for &k in self.cells.get(&key).map_or(&[][..], Vec::as_slice) {
                if !seen[k] {
                    seen[k] = true;
                    out.push(k);
                }
            }
        }
        for &k in out.iter() {
            seen[k] = false;
        }
    }
}

fn keys(tri: &Tri2) -> impl Iterator<Item = (i64, i64)> {
    let lo = tri[0].coord_min(tri[1]).coord_min(tri[2]);
    let hi = tri[0].coord_max(tri[1]).coord_max(tri[2]);
    let cell = |v: f32| (f64::from(v) / CELL).floor() as i64;
    let (x0, x1, y0, y1) = (cell(lo.x), cell(hi.x), cell(lo.y), cell(hi.y));
    (x0..=x1).flat_map(move |cx| (y0..=y1).map(move |cy| (cx, cy)))
}
