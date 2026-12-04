//! Schneidet einzelne Dreiecke an überlappenden Cuttern ab.

use godot::classes::Geometry2D;
use godot::prelude::*;

use super::geometry::{MIN_AREA2, Tri2, area2, lift, overlap, xz};
use super::grid::Grid;
use super::soup::TriSoup;

/// Höchster Höhenunterschied (m), bei dem ein Cutter noch schneidet
/// (`GraphGeometry.LEVEL_GAP`, Brücke über Straße bleibt ganz).
const LEVEL_GAP: f64 = 2.5;

/// Cutter-Menge mit Höhen und räumlichem Hash.
pub struct Clipper {
    tris: Vec<Tri2>,
    /// Höhe je Cutter; NaN oder fehlend = schneidet auf jeder Höhe.
    ys: Vec<f32>,
    grid: Grid,
    seen: Vec<bool>,
    found: Vec<usize>,
}

impl Clipper {
    /// `pad_ys`: fehlende Höhen mit NaN auffüllen (Schichtung), sonst
    /// gelten nur die übergebenen Höhen (wie `clip_surface`).
    pub fn new(tris: Vec<Tri2>, ys: &[f32], pad_ys: bool) -> Self {
        let mut ys = ys.to_vec();
        if pad_ys && ys.len() != tris.len() {
            ys.resize(tris.len(), f32::NAN);
        }
        let mut grid = Grid::default();
        for (id, tri) in tris.iter().enumerate() {
            grid.insert(id, tri);
        }
        let seen = vec![false; tris.len()];
        Self {
            tris,
            ys,
            grid,
            seen,
            found: Vec::new(),
        }
    }

    /// Nimmt die Dreiecke von `piece` als weitere Cutter auf.
    pub fn add_cutters(&mut self, piece: &TriSoup) {
        for (tri, y) in piece.tris_with_height() {
            let id = self.tris.len();
            self.grid.insert(id, &tri);
            self.tris.push(tri);
            self.ys.push(y);
            self.seen.push(false);
        }
    }

    /// Schneidet Dreieck a-b-c ab und schreibt die Reste nach `out`.
    pub fn clip_tri(&mut self, out: &mut TriSoup, [a, b, c]: [Vector3; 3]) {
        let tri_y = (f64::from(a.y) + f64::from(b.y) + f64::from(c.y)) / 3.0;
        let tri = [xz(a), xz(b), xz(c)];
        if area2(tri[0], tri[1], tri[2]) < MIN_AREA2 {
            return;
        }
        self.grid.candidates(&tri, &mut self.seen, &mut self.found);
        let cutters: Vec<&Tri2> = self
            .found
            .iter()
            .filter(|&&k| !(k < self.ys.len() && (f64::from(self.ys[k]) - tri_y).abs() > LEVEL_GAP))
            .map(|&k| &self.tris[k])
            .filter(|q| overlap(&tri, q))
            .collect();
        if cutters.is_empty() {
            out.add_tri(a, b, c);
            return;
        }
        let mut geo = Geometry2D::singleton();
        let mut parts = vec![PackedVector2Array::from(tri.as_slice())];
        for cutter in cutters {
            let cut = PackedVector2Array::from(cutter.as_slice());
            parts = parts
                .iter()
                .flat_map(|part| {
                    geo.clip_polygons(part, &cut)
                        .iter_shared()
                        .collect::<Vec<_>>()
                })
                .collect();
        }
        emit(&mut geo, out, &parts, [a, b, c]);
    }
}

/// Trianguliert die Reststücke und hebt sie auf die Ebene von a-b-c.
fn emit(
    geo: &mut Gd<Geometry2D>,
    out: &mut TriSoup,
    parts: &[PackedVector2Array],
    [a, b, c]: [Vector3; 3],
) {
    for poly in parts {
        if poly.len() < 3 || geo.is_polygon_clockwise(poly) {
            continue;
        }
        let p = poly.as_slice();
        let idx = geo.triangulate_polygon(poly);
        for t in idx.as_slice().as_chunks::<3>().0 {
            let (u, v, w) = (p[t[0] as usize], p[t[1] as usize], p[t[2] as usize]);
            if area2(u, v, w) < MIN_AREA2 {
                continue;
            }
            out.add_tri(lift(u, a, b, c), lift(v, a, b, c), lift(w, a, b, c));
        }
    }
}
