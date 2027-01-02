//! Street cross-section sweep (counterpart: `src/world/streets/street_profile_sweep.gd`).
//!
//! A street side is one profile swept along a chain of stations on the roadway edge:
//! curb face (vertical, looking at the roadway), curb top and sidewalk share their
//! vertices across the whole cross-section. Along junction corners the same sweep runs
//! on the corner edge, so arm ends and corners meet in identical vertices. Tight inner
//! corners fold the outer offsets into a wedge instead of crossing triangles.

mod emit;
mod flip;
mod offset;
#[cfg(test)]
mod tests;

use godot::prelude::*;

pub use emit::{Knot, Layers, sweep};
pub use offset::Station;

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct StreetSweepNative;

#[godot_api]
impl StreetSweepNative {
    /// `stations`: 9 floats each (bx, bz, y, nx, nz, miter, profile scale, sidewalk
    /// width, fall of its outer edge); `profile`: 3 floats per knot
    /// (d, lift, layer of the piece to the next knot). Returns one PackedVector3Array of
    /// unindexed triangle corners per layer (asphalt, curb, sidewalk).
    /// Delaunay flips for triangle indices `idx` of polygon points `pts` (outline stays).
    #[func]
    fn improve(pts: PackedVector2Array, idx: PackedInt32Array) -> PackedInt32Array {
        let p: Vec<[f64; 2]> = pts
            .as_slice()
            .iter()
            .map(|v| [v.x as f64, v.y as f64])
            .collect();
        let mut tris: Vec<[u32; 3]> = idx
            .as_slice()
            .as_chunks::<3>()
            .0
            .iter()
            .map(|t| t.map(|i| i as u32))
            .collect();
        flip::improve(&p, &mut tris);
        let flat: Vec<i32> = tris.iter().flat_map(|t| t.map(|i| i as i32)).collect();
        PackedInt32Array::from(flat.as_slice())
    }

    #[func]
    fn sweep(stations: PackedFloat64Array, profile: PackedFloat64Array) -> VarArray {
        let st: Vec<Station> = stations
            .as_slice()
            .as_chunks::<9>()
            .0
            .iter()
            .map(|c| Station {
                b: [c[0], c[1]],
                y: c[2],
                n: [c[3], c[4]],
                m: c[5],
                s: c[6],
                w: c[7],
                fall: c[8],
            })
            .collect();
        let knots: Vec<Knot> = profile
            .as_slice()
            .as_chunks::<3>()
            .0
            .iter()
            .map(|c| Knot {
                d: c[0],
                lift: c[1],
                layer: (c[2] as usize).min(2),
            })
            .collect();
        let mut out = Layers::default();
        sweep(&st, &knots, &mut out);
        let mut res = VarArray::new();
        for layer in &out.tris {
            let mut v = PackedVector3Array::new();
            for t in layer {
                for p in t {
                    v.push(Vector3::new(p[0] as f32, p[1] as f32, p[2] as f32));
                }
            }
            res.push(&v.to_variant());
        }
        res
    }
}
