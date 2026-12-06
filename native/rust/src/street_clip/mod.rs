//! Clipping of street surfaces at junctions (counterpart of
//! `src/world/streets/street_clip.gd`).
//!
//! Results are bit-identical to the GDScript version: polygon clipping and
//! triangulation still go through Godot's `Geometry2D`; only the loops, the
//! spatial hash and the overlap test run in Rust.

mod clipper;
mod geometry;
mod grid;
mod soup;

use godot::prelude::*;

use clipper::Clipper;
use soup::TriSoup;

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct StreetClipNative;

#[godot_api]
impl StreetClipNative {
    /// Merges surfaces; every triangle is clipped against the cutters and against
    /// all previously added triangles.
    ///
    /// `verts`/`indices`: one entry per surface. Returns `[verts, uvs, indices]`.
    #[func]
    fn layered(
        verts: Array<PackedVector3Array>,
        indices: Array<PackedInt32Array>,
        cutters: VarArray,
        ys: PackedFloat32Array,
    ) -> VarArray {
        let mut clipper = Clipper::new(geometry::triangles_from(&cutters), ys.as_slice(), true);
        let mut out = TriSoup::default();
        for (surf_v, surf_i) in verts.iter_shared().zip(indices.iter_shared()) {
            for tri in surf_i.as_slice().as_chunks::<3>().0 {
                let v = surf_v.as_slice();
                let corners = [v[tri[0] as usize], v[tri[1] as usize], v[tri[2] as usize]];
                let mut piece = TriSoup::default();
                clipper.clip_tri(&mut piece, corners);
                clipper.add_cutters(&piece);
                out.extend(&piece);
            }
        }
        out.to_godot()
    }

    /// New surface: surface minus all triangles from `cutters` (no layering).
    #[func]
    fn clip_surface(
        verts: PackedVector3Array,
        indices: PackedInt32Array,
        cutters: VarArray,
        ys: PackedFloat32Array,
    ) -> VarArray {
        let mut clipper = Clipper::new(geometry::triangles_from(&cutters), ys.as_slice(), false);
        let mut out = TriSoup::default();
        let v = verts.as_slice();
        for tri in indices.as_slice().as_chunks::<3>().0 {
            clipper.clip_tri(
                &mut out,
                [v[tri[0] as usize], v[tri[1] as usize], v[tri[2] as usize]],
            );
        }
        out.to_godot()
    }
}
