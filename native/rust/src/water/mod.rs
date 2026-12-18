//! Water bodies of the map (rivers and lakes), counterpart of `WaterSet` and `WaterBed`
//! in `src/world/terrain/water/`: river profile, bed cross-section and lake fill.

pub(crate) mod bed;
pub(crate) mod grid;
pub(crate) mod lake;
pub(crate) mod river;
pub(crate) mod works;

use godot::prelude::*;
use grid::Grid;
use river::RiverPoint;

/// Floats per river point in the packed arrays: x, z, width, depth, level.
const STRIDE: usize = 5;

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct WaterNative;

#[godot_api]
impl WaterNative {
    /// River through the clicked points `clicked` (xz): 5 floats per point
    /// (x, z, width, depth, level), source first, level never rising.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn river_build(
        heights: PackedFloat32Array,
        size: Vector2i,
        origin: Vector2,
        cell: f32,
        clicked: PackedVector2Array,
        width: f32,
        depth: f32,
        step: f32,
    ) -> PackedFloat32Array {
        let g = Grid {
            heights: heights.as_slice(),
            cols: size.x,
            rows: size.y,
            ox: origin.x,
            oz: origin.y,
            cell,
        };
        let pts: Vec<(f32, f32)> = clicked.as_slice().iter().map(|p| (p.x, p.y)).collect();
        pack(&river::build(&g, &pts, width, depth, step))
    }

    /// Water levels `levels` made monotone (running minimum, not below sea level).
    #[func]
    fn monotone(levels: PackedFloat32Array) -> PackedFloat32Array {
        let mut v = levels.as_slice().to_vec();
        river::monotone(&mut v);
        PackedFloat32Array::from(v.as_slice())
    }

    /// Height grid `hs` (`w * w`, point (j, k) at `start + (j, k) * step`) with the beds of
    /// all `rivers` (packed as in [`Self::river_build`]) carved in.
    #[func]
    fn carve_grid(
        rivers: Array<PackedFloat32Array>,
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
        let rs: Vec<Vec<RiverPoint>> = rivers.iter_shared().map(|r| unpack(r.as_slice())).collect();
        bed::carve(&rs, &mut v, w, (start.x, start.y), step);
        PackedFloat32Array::from(v.as_slice())
    }

    /// Nearest place of the river `r` to `p`: [distance, half width, depth, level]; empty for
    /// a river with fewer than two points.
    #[func]
    fn river_near(r: PackedFloat32Array, p: Vector2) -> PackedFloat32Array {
        match bed::nearest(&unpack(r.as_slice()), p.x, p.y) {
            Some(n) => PackedFloat32Array::from([n.d, n.half, n.depth, n.level].as_slice()),
            None => PackedFloat32Array::new(),
        }
    }

    /// Lake at `seed` (xz) up to `level`: {"zellen": cell indices, "pegel": level used}.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn lake_fill(
        heights: PackedFloat32Array,
        size: Vector2i,
        origin: Vector2,
        cell: f32,
        seed: Vector2,
        level: f32,
        max_cells: i32,
    ) -> VarDictionary {
        let g = Grid {
            heights: heights.as_slice(),
            cols: size.x,
            rows: size.y,
            ox: origin.x,
            oz: origin.y,
            cell,
        };
        let (cells, lv) = lake::fill(
            &g,
            g.cell_of(seed.x, seed.y),
            level,
            max_cells.max(0) as usize,
        );
        let mut out = VarDictionary::new();
        out.set("zellen", &PackedInt32Array::from(cells.as_slice()));
        out.set("pegel", lv);
        out
    }
}

pub(crate) fn pack(r: &[RiverPoint]) -> PackedFloat32Array {
    let v: Vec<f32> = r
        .iter()
        .flat_map(|p| [p.x, p.z, p.width, p.depth, p.level])
        .collect();
    PackedFloat32Array::from(v.as_slice())
}

pub(crate) fn unpack(v: &[f32]) -> Vec<RiverPoint> {
    v.as_chunks::<STRIDE>()
        .0
        .iter()
        .map(|c| RiverPoint {
            x: c[0],
            z: c[1],
            width: c[2],
            depth: c[3],
            level: c[4],
        })
        .collect()
}
