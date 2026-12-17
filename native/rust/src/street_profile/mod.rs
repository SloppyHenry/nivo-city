//! Longitudinal street profiles (counterpart of `src/world/terrain/terrain_follow.gd`).
//!
//! Streets start from the terrain, keep the grade limit of their class, are rounded
//! at crests and sags and meet at junctions on one flat height. Where the limit cannot
//! follow the terrain, the street lies above or below it (embankment/cut via
//! `ConformedHeight`). Lines with a stored profile stay as they are and fix their nodes.

mod field;
mod line;
mod network;
mod split;
#[cfg(test)]
mod tests;

use godot::prelude::*;

use field::Field;
use line::LineSpec;
use network::NetLine;

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct StreetProfileNative;

#[godot_api]
impl StreetProfileNative {
    /// Profiles for all `lines` on the height grid (`heights`, `size` = cells x/z,
    /// `origin`, `cell`; empty = flat). `fixed[i]` != 0 keeps line i as given.
    /// `params`: three values per line (grade limit, band half width, rounding half window).
    #[func]
    fn network(
        heights: PackedFloat32Array,
        size: Vector2i,
        origin: Vector2,
        cell: f32,
        lines: Array<PackedVector3Array>,
        fixed: PackedByteArray,
        params: PackedFloat32Array,
    ) -> Array<PackedVector3Array> {
        let field = make_field(heights.as_slice(), size, origin, cell);
        let p = params.as_slice();
        let f = fixed.as_slice();
        let net: Vec<NetLine> = lines
            .iter_shared()
            .enumerate()
            .map(|(i, l)| NetLine {
                pts: l.as_slice().iter().map(|v| [v.x, v.y, v.z]).collect(),
                fixed: f.get(i).is_some_and(|b| *b != 0),
                limit: p.get(3 * i).copied().unwrap_or(0.06),
                half: p.get(3 * i + 1).copied().unwrap_or(0.0),
                round: p.get(3 * i + 2).copied().unwrap_or(0.0),
            })
            .collect();
        let (pieces, ranges) = split::cut(&net);
        let solved = network::solve(&field, &pieces);
        split::join(&solved, &ranges)
            .iter()
            .map(|pts| to_packed(pts))
            .collect()
    }

    /// Profile of one line between the heights of its first and last point.
    /// `params`: grade limit, plateau at start, plateau at end, rounding half window.
    #[func]
    fn line(
        heights: PackedFloat32Array,
        size: Vector2i,
        origin: Vector2,
        cell: f32,
        pts: PackedVector3Array,
        params: PackedFloat32Array,
    ) -> PackedVector3Array {
        let s = pts.as_slice();
        if s.len() < 2 {
            return pts;
        }
        let field = make_field(heights.as_slice(), size, origin, cell);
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
}

fn make_field(heights: &[f32], size: Vector2i, origin: Vector2, cell: f32) -> Field<'_> {
    Field {
        heights,
        cols: size.x.max(0) as usize,
        rows: size.y.max(0) as usize,
        origin: [origin.x, origin.y],
        cell: cell.max(0.01),
    }
}

fn to_packed(pts: &[[f32; 3]]) -> PackedVector3Array {
    pts.iter().map(|p| Vector3::new(p[0], p[1], p[2])).collect()
}
