//! Water structures (counterpart of `WaterWorks` in `src/world/terrain/water/`): shore wall,
//! quay, harbour basin, dam with its lake, waterfalls and rapids.

pub(crate) mod dam;
pub(crate) mod falls;
pub(crate) mod front;
#[cfg(test)]
mod front_tests;
pub(crate) mod shape;

use crate::water::grid::Grid;
use crate::water::{pack, unpack};
use godot::prelude::*;
use shape::Work;

/// Header floats of a packed structure: kind, crest, level, depth, side, point count.
const HEAD: usize = 6;

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct WaterWorksNative;

#[godot_api]
impl WaterWorksNative {
    /// Height grid `hs` (`w * w`, point (j, k) at `start + (j, k) * step`) shaped by all
    /// structures `works` (packed: kind, crest, level, depth, side, n, then x, z, open per point).
    #[func]
    fn carve_grid(
        works: Array<PackedFloat32Array>,
        hs: PackedFloat32Array,
        w: i32,
        start: Vector2,
        step: f32,
    ) -> PackedFloat32Array {
        let mut v = hs.as_slice().to_vec();
        let w = w.max(0) as usize;
        if v.len() != w * w {
            return hs;
        }
        let ws: Vec<Work> = works
            .iter_shared()
            .filter_map(|p| decode(p.as_slice()))
            .collect();
        shape::carve(&ws, &mut v, w, (start.x, start.y), step);
        PackedFloat32Array::from(v.as_slice())
    }

    /// Land side of the line `pts`: +1 if the ground left of the drawing direction is higher.
    #[func]
    fn land_side(
        heights: PackedFloat32Array,
        size: Vector2i,
        origin: Vector2,
        cell: f32,
        pts: PackedVector2Array,
    ) -> f32 {
        let g = grid(&heights, size, origin, cell);
        let (mut left, mut right) = (0.0, 0.0);
        for w in pts.as_slice().windows(2) {
            let d = (w[1] - w[0]).normalized_or_zero();
            let m = (w[0] + w[1]) * 0.5;
            let n = Vector2::new(-d.y, d.x) * 12.0;
            left += g.height_at(m.x + n.x, m.y + n.y);
            right += g.height_at(m.x - n.x, m.y - n.y);
        }
        if left >= right { 1.0 } else { -1.0 }
    }

    /// Lake behind dam `a`–`b`: {"zellen", "pegel", "punkt" (seed)}.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn dam_fill(
        heights: PackedFloat32Array,
        size: Vector2i,
        origin: Vector2,
        cell: f32,
        a: Vector2,
        b: Vector2,
        crest: f32,
        level: f32,
        max_cells: i32,
    ) -> VarDictionary {
        let g = grid(&heights, size, origin, cell);
        let (pa, pb) = ((a.x, a.y), (b.x, b.y));
        let (cells, lv) = dam::fill(&g, pa, pb, crest, level, max_cells.max(0) as usize);
        let s = dam::seed(&g, pa, pb);
        let mut out = VarDictionary::new();
        out.set("zellen", &PackedInt32Array::from(cells.as_slice()));
        out.set("pegel", lv);
        out.set("punkt", Vector2::new(s.0, s.1));
        out
    }

    /// Falls and rapids of river `r` for step height `step`: 4 floats each
    /// (first index, last index, drop, 1 = fall / 0 = rapid).
    #[func]
    fn falls(r: PackedFloat32Array, step: f32) -> PackedFloat32Array {
        let v: Vec<f32> = falls::detect(&unpack(r.as_slice()), step)
            .iter()
            .flat_map(|f| {
                [
                    f.from as f32,
                    f.to as f32,
                    f.drop,
                    if f.fall { 1.0 } else { 0.0 },
                ]
            })
            .collect();
        PackedFloat32Array::from(v.as_slice())
    }

    /// River `r` with a fall of `height` m set at point `at`.
    #[func]
    fn set_fall(r: PackedFloat32Array, at: i32, height: f32) -> PackedFloat32Array {
        let mut pts = unpack(r.as_slice());
        let mut levels: Vec<f32> = pts.iter().map(|p| p.level).collect();
        falls::set_fall(&mut levels, at.max(0) as usize, height);
        for (p, l) in pts.iter_mut().zip(levels) {
            p.level = l;
        }
        pack(&pts)
    }
}

fn grid<'a>(
    heights: &'a PackedFloat32Array,
    size: Vector2i,
    origin: Vector2,
    cell: f32,
) -> Grid<'a> {
    Grid {
        heights: heights.as_slice(),
        cols: size.x,
        rows: size.y,
        ox: origin.x,
        oz: origin.y,
        cell,
    }
}

/// Structure from its packed form; None if broken.
pub fn decode(v: &[f32]) -> Option<Work> {
    if v.len() < HEAD {
        return None;
    }
    let n = v[5] as usize;
    if n < 2 || v.len() != HEAD + n * 3 || !(0.0..=3.0).contains(&v[0]) {
        return None;
    }
    let pts = (0..n)
        .map(|i| (v[HEAD + i * 3], v[HEAD + i * 3 + 1]))
        .collect();
    let open = (0..n).map(|i| v[HEAD + i * 3 + 2] > 0.5).collect();
    Some(Work {
        kind: v[0] as u8,
        crest: v[1],
        level: v[2],
        depth: v[3],
        side: v[4],
        pts,
        open,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn decode_checks_the_layout() {
        let ok = [1.0, 3.0, 0.0, 2.0, -1.0, 2.0, 0.0, 0.0, 0.0, 0.0, 50.0, 0.0];
        let w = decode(&ok).expect("quay");
        assert_eq!(w.kind, shape::QUAY);
        assert_eq!(w.pts, vec![(0.0, 0.0), (0.0, 50.0)]);
        assert!(decode(&ok[..10]).is_none(), "too short");
        assert!(decode(&[9.0, 0.0, 0.0, 0.0, 0.0, 2.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0]).is_none());
    }
}
