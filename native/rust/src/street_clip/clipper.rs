//! Clips individual triangles against overlapping cutters.

use godot::classes::Geometry2D;
use godot::prelude::*;

use super::geometry::{MIN_AREA2, Tri2, area2, is_upright, lift, overlap, xz};
use super::grid::Grid;
use super::soup::TriSoup;
use crate::mesh_cut;

/// Largest height difference (m) at which a cutter still clips
/// (`GraphGeometry.LEVEL_GAP`; a bridge over a street stays whole).
const LEVEL_GAP: f64 = 2.5;
/// Shrink (m) for pieces the triangulation rejects (`StreetClip.SHRINK`).
const SHRINK: f64 = 0.002;

/// Set of cutters with heights and a spatial hash.
pub struct Clipper {
    tris: Vec<Tri2>,
    /// Height per cutter; NaN or missing = clips at any height.
    ys: Vec<f32>,
    grid: Grid,
    seen: Vec<bool>,
    found: Vec<usize>,
}

impl Clipper {
    /// `pad_ys`: fill missing heights with NaN (layering); otherwise only the
    /// given heights apply (like `clip_surface`).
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

    /// Adds the triangles of `piece` as further cutters.
    pub fn add_cutters(&mut self, piece: &TriSoup) {
        for (tri, y) in piece.tris_with_height() {
            let id = self.tris.len();
            self.grid.insert(id, &tri);
            self.tris.push(tri);
            self.ys.push(y);
            self.seen.push(false);
        }
    }

    /// Clips triangle a-b-c and writes the remaining pieces to `out`.
    pub fn clip_tri(&mut self, out: &mut TriSoup, [a, b, c]: [Vector3; 3]) {
        let tri_y = (f64::from(a.y) + f64::from(b.y) + f64::from(c.y)) / 3.0;
        let tri = [xz(a), xz(b), xz(c)];
        let upright = is_upright(a, b, c);
        if !upright && area2(tri[0], tri[1], tri[2]) < MIN_AREA2 {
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
        if upright {
            let left = mesh_cut::left_of([a, b, c], cutters.into_iter().copied());
            out.verts.extend(left);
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

/// Triangulates the remaining pieces and lifts them onto the plane of a-b-c.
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
        if idx.is_empty() {
            emit_shrunk(geo, out, poly, [a, b, c]);
            continue;
        }
        for t in idx.as_slice().as_chunks::<3>().0 {
            let (u, v, w) = (p[t[0] as usize], p[t[1] as usize], p[t[2] as usize]);
            if area2(u, v, w) < MIN_AREA2 {
                continue;
            }
            out.add_tri(lift(u, a, b, c), lift(v, a, b, c), lift(w, a, b, c));
        }
    }
}

/// Fallback for a self-touching piece (after clipping against slivers): shrink
/// so touching vertices separate, then emit the parts (as `_emit_shrunk`).
fn emit_shrunk(
    geo: &mut Gd<Geometry2D>,
    out: &mut TriSoup,
    poly: &PackedVector2Array,
    abc: [Vector3; 3],
) {
    let shrunk = geo
        .offset_polygon_ex(poly, -SHRINK as f32)
        .join_type(godot::classes::geometry_2d::PolyJoinType::MITER)
        .done();
    let parts: Vec<PackedVector2Array> = shrunk
        .iter_shared()
        .filter(|q| {
            q.len() >= 3 && !geo.is_polygon_clockwise(q) && !geo.triangulate_polygon(q).is_empty()
        })
        .collect();
    emit(geo, out, &parts, abc);
}
