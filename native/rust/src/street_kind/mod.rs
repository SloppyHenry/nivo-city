//! Bridges and tunnels: construction kind per stretch of a street ([`classify`]), pier
//! places ([`piers`]) and grade-separated crossings ([`cross`]). Counterpart of
//! `src/world/streets/street_kind.gd`.

pub mod classify;
pub mod cross;
pub mod piers;
pub mod sample;
#[cfg(test)]
mod tests;

use godot::prelude::*;

use crate::street_profile::{make_field, water_of};
pub use sample::{lowest_over_water, samples};

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct StreetKindNative;

#[godot_api]
impl StreetKindNative {
    /// Stretches per line: three floats each (start station, end station, kind) on the
    /// height grid and `water` (as in `StreetProfileNative.network`). `forced[i]` = kind
    /// line i was built as (0 = automatic, 2 = bridge, 3 = tunnel).
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn kinds(
        heights: PackedFloat32Array,
        size: Vector2i,
        origin: Vector2,
        cell: f32,
        water: VarDictionary,
        lines: Array<PackedVector3Array>,
        forced: PackedByteArray,
    ) -> Array<PackedFloat32Array> {
        let w = water_of(heights.as_slice(), size, &water);
        let mut field = make_field(heights.as_slice(), size, origin, cell);
        field.water = w.as_ref();
        let f = forced.as_slice();
        lines
            .iter_shared()
            .enumerate()
            .map(|(i, l)| {
                let pts: Vec<[f32; 3]> = l.as_slice().iter().map(|v| [v.x, v.y, v.z]).collect();
                let runs =
                    classify::classify(&samples(&field, &pts), f.get(i).copied().unwrap_or(0));
                let flat: Vec<f32> = runs
                    .iter()
                    .flat_map(|r| [r.0, r.1, f32::from(r.2)])
                    .collect();
                PackedFloat32Array::from(flat.as_slice())
            })
            .collect()
    }

    /// Where line `line` stays below the clearance over water ([`WATER_CLEAR`]): [station,
    /// missing height in m] of the worst place, empty if it keeps the clearance everywhere.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn water_gap(
        heights: PackedFloat32Array,
        size: Vector2i,
        origin: Vector2,
        cell: f32,
        water: VarDictionary,
        line: PackedVector3Array,
    ) -> PackedFloat32Array {
        let w = water_of(heights.as_slice(), size, &water);
        let mut field = make_field(heights.as_slice(), size, origin, cell);
        field.water = w.as_ref();
        let pts: Vec<[f32; 3]> = line.as_slice().iter().map(|v| [v.x, v.y, v.z]).collect();
        match lowest_over_water(&samples(&field, &pts)) {
            Some((s, miss)) => PackedFloat32Array::from([s, miss].as_slice()),
            None => PackedFloat32Array::new(),
        }
    }

    /// Pier stations of a bridge of length `len`; `blocked[i]` = place `i * step` is in
    /// water or on a street.
    #[func]
    fn piers(len: f32, step: f32, blocked: PackedByteArray) -> PackedFloat32Array {
        let b: Vec<bool> = blocked.as_slice().iter().map(|v| *v != 0).collect();
        PackedFloat32Array::from(piers::place(len, step, &b).as_slice())
    }

    /// Crossings of `line` with `others`: six floats each (station, x, z, new height,
    /// other height, other line index), by station.
    #[func]
    fn crossings(
        line: PackedVector3Array,
        others: Array<PackedVector3Array>,
    ) -> PackedFloat32Array {
        let l: Vec<[f32; 3]> = line.as_slice().iter().map(|v| [v.x, v.y, v.z]).collect();
        let o: Vec<Vec<[f32; 3]>> = others
            .iter_shared()
            .map(|p| p.as_slice().iter().map(|v| [v.x, v.y, v.z]).collect())
            .collect();
        let flat: Vec<f32> = cross::crossings(&l, &o)
            .iter()
            .flat_map(|c| [c.s, c.x, c.z, c.y_new, c.y_other, c.other as f32])
            .collect();
        PackedFloat32Array::from(flat.as_slice())
    }
}
