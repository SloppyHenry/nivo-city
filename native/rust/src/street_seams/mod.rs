//! Seam checker of the street surfaces (counterpart: `src/world/streets/rules/street_seam_check.gd`).
//!
//! Measures how cleanly the street meshes fit together, independent of how they were
//! built: gaps and height steps at open edges, overlaps within a layer, roadway width
//! swing, kinks of the roadway edge lines, sliver triangles and uncovered spots in the
//! expected footprint (sidewalk holes). Layers: 0 asphalt, 1 curb, 2 sidewalk, 3 other
//! cover (plazas, decks).

mod holes;
mod lines;
mod mesh;
mod report;
mod seams;
#[cfg(test)]
mod tests;

use godot::prelude::*;

pub use lines::Line;
pub use mesh::{Mesh, Tri};
use report::Worst;

/// Limit (m, m², degrees) above which a finding is counted.
pub const LIMIT_M: f64 = 0.01;
pub const LIMIT_KINK_DEG: f64 = 2.0;

/// All measures, worst value first.
pub struct Findings {
    pub items: Vec<(&'static str, Worst)>,
}

/// Runs every check.
pub fn measure(mesh: &Mesh, lines: &[Line], hulls: &[Vec<(f64, f64)>]) -> Findings {
    let mut gap = Worst::new(LIMIT_M);
    let mut step = Worst::new(LIMIT_M);
    seams::gaps_and_steps(mesh, &mut gap, &mut step);
    let mut over = Worst::new(LIMIT_M);
    seams::overlaps(mesh, &mut over);
    let mut swing = Worst::new(LIMIT_M);
    let mut dev = Worst::new(LIMIT_M);
    let mut kink = Worst::new(LIMIT_KINK_DEG);
    lines::width_and_kinks(mesh, lines, &mut swing, &mut dev, &mut kink);
    let mut sliver = Worst::new(0.0);
    seams::slivers(mesh, &mut sliver);
    let mut hole = Worst::new(0.0);
    holes::holes(mesh, lines, hulls, &mut hole);
    Findings {
        items: vec![
            ("luecke", gap),
            ("stufe", step),
            ("ueberlappung", over),
            ("breite_schwankung", swing),
            ("breite_abweichung", dev),
            ("knick_grad", kink),
            ("splitter", sliver),
            ("gehweg_loch", hole),
        ],
    }
}

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct StreetSeamsNative;

#[godot_api]
impl StreetSeamsNative {
    /// `verts`/`indices`: one entry per layer (0 asphalt, 1 curb, 2 sidewalk, 3 other).
    /// `line_pts`: center polyline per street edge; `line_info`: 6 floats per edge
    /// (half, band, s0, s1, w0, w1). `hulls`: expected junction footprints (xz).
    /// Returns name -> [max, count, Vector2 position of the max, PackedVector3Array of the
    /// worst places as (x, value, z)].
    #[func]
    fn measure(
        verts: Array<PackedVector3Array>,
        indices: Array<PackedInt32Array>,
        line_pts: Array<PackedVector3Array>,
        line_info: PackedFloat64Array,
        hulls: Array<PackedVector2Array>,
    ) -> VarDictionary {
        let mut mesh = Mesh::default();
        for (layer, (v, i)) in verts.iter_shared().zip(indices.iter_shared()).enumerate() {
            let v = v.as_slice();
            for tri in i.as_slice().as_chunks::<3>().0 {
                let p = tri.map(|k| {
                    let q = v[k as usize];
                    [q.x as f64, q.y as f64, q.z as f64]
                });
                mesh.add(Tri { p, layer });
            }
        }
        let info = line_info.as_slice();
        let lines: Vec<Line> = line_pts
            .iter_shared()
            .enumerate()
            .map(|(k, pts)| {
                let f = &info[k * 6..k * 6 + 6];
                Line {
                    pts: pts
                        .as_slice()
                        .iter()
                        .map(|q| [q.x as f64, q.y as f64, q.z as f64])
                        .collect(),
                    half: f[0],
                    band: f[1],
                    s0: f[2],
                    s1: f[3],
                    w0: f[4],
                    w1: f[5],
                }
            })
            .collect();
        let hulls: Vec<Vec<(f64, f64)>> = hulls
            .iter_shared()
            .map(|h| {
                h.as_slice()
                    .iter()
                    .map(|p| (p.x as f64, p.y as f64))
                    .collect()
            })
            .collect();
        let mut out = VarDictionary::new();
        for (name, w) in measure(&mesh, &lines, &hulls).items {
            let mut top = PackedVector3Array::new();
            for t in &w.top {
                top.push(Vector3::new(t.1 as f32, t.0 as f32, t.2 as f32));
            }
            let row = varray![
                w.max,
                w.count as i64,
                Vector2::new(w.x as f32, w.z as f32),
                &top.to_variant()
            ];
            out.set(name, &row);
        }
        out
    }
}
