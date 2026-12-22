//! Longitudinal street profiles (counterpart of `src/world/terrain/terrain_follow.gd`).
//!
//! Streets start from the terrain, keep the grade limit of their class, are rounded
//! at crests and sags and meet at junctions on one flat height. Where the limit cannot
//! follow the terrain, the street lies above or below it (embankment/cut via
//! `ConformedHeight`). Lines with a stored profile stay as they are and fix their nodes.

pub(crate) mod field;
pub(crate) mod line;
mod network;
mod split;
mod straight;
#[cfg(test)]
mod tests;

use godot::prelude::*;

use field::{Field, Water};
use line::LineSpec;
use network::NetLine;

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct StreetProfileNative;

#[godot_api]
impl StreetProfileNative {
    /// Profiles for all `lines` on the height grid (`heights`, `size` = cells x/z,
    /// `origin`, `cell`; empty = flat). `fixed[i]` bit 1 keeps line i as given, bit 2
    /// marks a forced bridge or tunnel (no junctions where it crosses other lines).
    /// `params`: three values per line (grade limit, band half width, rounding half window).
    /// `nodes`: map node at both ends of every line (-1 unknown).
    /// `water`: see [`water_of`]; streets keep their clearance over it.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn network(
        heights: PackedFloat32Array,
        size: Vector2i,
        origin: Vector2,
        cell: f32,
        lines: Array<PackedVector3Array>,
        fixed: PackedByteArray,
        params: PackedFloat32Array,
        nodes: PackedInt32Array,
        water: VarDictionary,
    ) -> Array<PackedVector3Array> {
        let w = water_of(heights.as_slice(), size, &water);
        let mut field = make_field(heights.as_slice(), size, origin, cell);
        field.water = w.as_ref();
        let p = params.as_slice();
        let f = fixed.as_slice();
        let n = nodes.as_slice();
        let node = |i: usize| n.get(i).copied().unwrap_or(-1);
        let net: Vec<NetLine> = lines
            .iter_shared()
            .enumerate()
            .map(|(i, l)| NetLine {
                pts: l.as_slice().iter().map(|v| [v.x, v.y, v.z]).collect(),
                fixed: f.get(i).is_some_and(|b| b & 1 != 0),
                separate: f.get(i).is_some_and(|b| b & 2 != 0),
                nodes: [node(2 * i), node(2 * i + 1)],
                limit: p.get(3 * i).copied().unwrap_or(0.06),
                half: p.get(3 * i + 1).copied().unwrap_or(0.0),
                round: p.get(3 * i + 2).copied().unwrap_or(0.0),
            })
            .collect();
        let (pieces, ranges) = split::cut(&field, &net);
        let solved = network::solve(&field, &pieces);
        split::join(&solved, &ranges)
            .iter()
            .map(|pts| to_packed(pts))
            .collect()
    }

    /// Profile of one line between the heights of its first and last point.
    /// `params`: grade limit, plateau at start, plateau at end, rounding half window.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn line(
        heights: PackedFloat32Array,
        size: Vector2i,
        origin: Vector2,
        cell: f32,
        pts: PackedVector3Array,
        params: PackedFloat32Array,
        water: VarDictionary,
    ) -> PackedVector3Array {
        let s = pts.as_slice();
        if s.len() < 2 {
            return pts;
        }
        let w = water_of(heights.as_slice(), size, &water);
        let mut field = make_field(heights.as_slice(), size, origin, cell);
        field.water = w.as_ref();
        let xz: Vec<[f32; 2]> = s.iter().map(|v| [v.x, v.z]).collect();
        let p = params.as_slice();
        let get = |i: usize| p.get(i).copied().unwrap_or(0.0);
        let spec = LineSpec {
            pts: &xz,
            ya: s[0].y,
            yb: s[s.len() - 1].y,
            limit: get(0),
            flat_a: get(1),
            flat_b: get(2),
            round: get(3),
        };
        to_packed(&line::profile(&field, &spec))
    }

    /// Profile of a raised or lowered line: evenly from the height of its first to that of
    /// its last point, off the terrain, rounded over `round` m at both ends (see
    /// [`straight`]). `limit`: grade limit of the class.
    #[func]
    fn straight(pts: PackedVector3Array, limit: f32, round: f32) -> PackedVector3Array {
        let s = pts.as_slice();
        if s.len() < 2 {
            return pts;
        }
        let xz: Vec<[f32; 2]> = s.iter().map(|v| [v.x, v.z]).collect();
        to_packed(&straight::straight(
            &xz,
            s[0].y,
            s[s.len() - 1].y,
            limit,
            round,
        ))
    }
}

pub(crate) fn make_field(heights: &[f32], size: Vector2i, origin: Vector2, cell: f32) -> Field<'_> {
    Field {
        heights,
        cols: size.x.max(0) as usize,
        rows: size.y.max(0) as usize,
        origin: [origin.x, origin.y],
        cell: cell.max(0.01),
        water: None,
    }
}

/// Sea level (`HeightField.SEA_LEVEL`).
const SEA: f32 = -0.4;

/// Water from GDScript (`TerrainFollowNative.water`): "wasser" = water flag per cell (sea,
/// canal, painted), "see_zellen"/"see_pegel" = lake cells and their level, "fluesse" =
/// packed rivers (`WaterSet.rivers`). Cells below sea level count as sea. None if dry.
pub(crate) fn water_of(heights: &[f32], size: Vector2i, d: &VarDictionary) -> Option<Water> {
    let flags: PackedByteArray = d.get("wasser").and_then(|v| v.try_to().ok())?;
    let n = (size.x.max(0) * size.y.max(0)) as usize;
    let mut cells = vec![f32::NAN; n];
    let fl = flags.as_slice();
    for (i, c) in cells.iter_mut().enumerate() {
        let below = heights.get(i).is_some_and(|h| *h < SEA);
        if fl.get(i).is_some_and(|b| *b != 0) || below {
            *c = SEA;
        }
    }
    let lc: PackedInt32Array = d
        .get("see_zellen")
        .and_then(|v| v.try_to().ok())
        .unwrap_or_default();
    let ll: PackedFloat32Array = d
        .get("see_pegel")
        .and_then(|v| v.try_to().ok())
        .unwrap_or_default();
    for (ci, lv) in lc.as_slice().iter().zip(ll.as_slice()) {
        if let Some(c) = cells.get_mut(*ci as usize) {
            *c = *lv;
        }
    }
    let rs: Array<PackedFloat32Array> = d
        .get("fluesse")
        .and_then(|v| v.try_to().ok())
        .unwrap_or_default();
    let rivers = rs
        .iter_shared()
        .map(|r| crate::water::unpack(r.as_slice()))
        .collect();
    let w = Water::new(cells, rivers);
    (!w.is_empty()).then_some(w)
}

fn to_packed(pts: &[[f32; 3]]) -> PackedVector3Array {
    pts.iter().map(|p| Vector3::new(p[0], p[1], p[2])).collect()
}
