//! Zuschnitt von Straßenflächen an Kreuzungen (Gegenstück zu
//! `src/world/streets/street_clip.gd`).
//!
//! Die Ergebnisse sind bitgleich zur GDScript-Fassung: Polygon-Schnitt und
//! Triangulierung laufen weiter über Godots `Geometry2D`, nur die Schleifen,
//! der räumliche Hash und der Überlappungstest laufen in Rust.

mod clipper;
mod geometry;
mod grid;
mod soup;

use godot::prelude::*;

use clipper::Clipper;
use soup::TriSoup;

/// Statische Schnittstelle für GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct StreetClipNative;

#[godot_api]
impl StreetClipNative {
    /// Fasst Flächen zusammen; jedes Dreieck wird an den Cuttern und an allen
    /// vorher eingefügten Dreiecken abgeschnitten.
    ///
    /// `verts`/`indices`: je Fläche ein Eintrag. Rückgabe: `[verts, uvs, indices]`.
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

    /// Neue Fläche: Fläche minus alle Dreiecke aus `cutters` (ohne Schichtung).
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
