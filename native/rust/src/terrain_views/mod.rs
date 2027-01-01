//! `TerrainViewsNative`: rasters of the map editor's views (contour labels, slope stages,
//! water flow, polygon fill) and the changed area of the height grid. Pure kernels in the
//! submodules, this file only converts the Godot types.

mod contours;
mod flow;
mod grid;
mod raster;
mod slope;
#[cfg(test)]
mod tests;
mod thin;

use godot::prelude::*;
use grid::{Grid, Rect};

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct TerrainViewsNative;

fn grid(h: &PackedFloat32Array, size: Vector2i, cell: f32) -> Grid<'_> {
    Grid {
        h: h.as_slice(),
        cols: size.x,
        rows: size.y,
        cell,
    }
}

fn rect(r: Rect2i) -> Rect {
    Rect {
        x0: r.position.x,
        z0: r.position.y,
        x1: r.end().x,
        z1: r.end().y,
    }
}

fn flat(v: Vec<[f32; 4]>) -> PackedFloat32Array {
    let f: Vec<f32> = v.into_iter().flatten().collect();
    PackedFloat32Array::from(f.as_slice())
}

#[godot_api]
impl TerrainViewsNative {
    /// Triangles of a square grid mesh without the ones nobody sees ([thin]): one index list per
    /// row of `limits` (below, above, look, blind). Empty if the arrays are no such grid.
    #[func]
    fn thin(
        points: PackedVector3Array,
        normals: PackedVector3Array,
        colors: PackedColorArray,
        limits: PackedVector4Array,
    ) -> Array<PackedInt32Array> {
        let count = points.len();
        let side = (count as f64).sqrt().round() as usize;
        let whole = side > 2 && side * side == count && (side - 1).is_power_of_two();
        if !whole || normals.len() != count || colors.len() != count {
            return Array::new();
        }
        let points = points.as_slice();
        let height: Vec<f32> = points.iter().map(|p| p.y).collect();
        let look: Vec<[f32; 7]> = colors
            .as_slice()
            .iter()
            .zip(normals.as_slice())
            .map(|(c, n)| [c.r, c.g, c.b, c.a, n.x, n.y, n.z])
            .collect();
        // Single points may have been moved to a shore, so measure across the whole tile.
        let (from, to) = points
            .iter()
            .fold((f32::INFINITY, f32::NEG_INFINITY), |(a, b), p| {
                (a.min(p.x), b.max(p.x))
            });
        let tile = thin::Tile {
            side,
            step: (to - from) / (side - 1) as f32,
            height: &height,
            look: &look,
        };
        let stage = |l: &Vector4| {
            let lim = thin::Limits {
                below: l.x,
                above: l.y,
                look: l.z,
                blind: l.w,
            };
            PackedInt32Array::from(tile.thin(&lim).as_slice())
        };
        limits.as_slice().iter().map(stage).collect()
    }

    /// Slope stage per cell of `r` (row by row): how many of the ascending grade `limits`
    /// (m per m) the cell reaches. Empty for an unusable grid.
    #[func]
    fn slope_stages(
        heights: PackedFloat32Array,
        size: Vector2i,
        cell: f32,
        r: Rect2i,
        limits: PackedFloat32Array,
    ) -> PackedByteArray {
        let g = grid(&heights, size, cell);
        if !g.valid() {
            return PackedByteArray::new();
        }
        PackedByteArray::from(slope::stages(&g, rect(r), limits.as_slice()).as_slice())
    }

    /// Water flow, four bytes per cell: amount (log of the cells draining through),
    /// direction 1..8 (0 = none), depression depth (0…`sink_max` m), water flag.
    /// `wet`: one byte per cell, non-zero for water (an outlet like the map edge).
    #[func]
    fn flow(
        heights: PackedFloat32Array,
        size: Vector2i,
        wet: PackedByteArray,
        sink_max: f32,
    ) -> PackedByteArray {
        let g = grid(&heights, size, 1.0);
        if !g.valid() {
            return PackedByteArray::new();
        }
        let f = flow::run(&g, wet.as_slice());
        PackedByteArray::from(flow::pack(&g, &f, wet.as_slice(), sink_max).as_slice())
    }

    /// Height numbers on the strong contour lines (every `major` m) inside `r`, at most one
    /// per line and block of `spacing` cells: x, z (in cells, 0 = first cell center),
    /// level, angle of the line.
    #[func]
    fn contour_labels(
        heights: PackedFloat32Array,
        size: Vector2i,
        r: Rect2i,
        major: f32,
        spacing: i32,
    ) -> PackedFloat32Array {
        let g = grid(&heights, size, 1.0);
        if !g.valid() {
            return PackedFloat32Array::new();
        }
        flat(contours::labels(&g, rect(r), major, spacing))
    }

    /// Segments (x0, z0, x1, z1 in cells) of the contour line at `level`.
    #[func]
    fn contour_segments(
        heights: PackedFloat32Array,
        size: Vector2i,
        level: f32,
    ) -> PackedFloat32Array {
        let g = grid(&heights, size, 1.0);
        if !g.valid() {
            return PackedFloat32Array::new();
        }
        flat(contours::segments(&g, level))
    }

    /// Raster of `size` cells (corner `origin`, edge `cell` m): per cell 1 + the id of the
    /// last polygon holding its center (`ids[k]`, else k; ids 0…254), 0 outside.
    #[func]
    fn fill_polygons(
        polys: Array<PackedVector2Array>,
        ids: PackedInt32Array,
        size: Vector2i,
        origin: Vector2,
        cell: f32,
    ) -> PackedByteArray {
        let ps: Vec<Vec<(f32, f32)>> = polys
            .iter_shared()
            .map(|p| p.as_slice().iter().map(|v| (v.x, v.y)).collect())
            .collect();
        let f = raster::Frame {
            cols: size.x,
            rows: size.y,
            ox: origin.x,
            oz: origin.y,
            cell,
        };
        let ids = raster::fill(&f, &ps, ids.as_slice());
        let out: Vec<u8> = ids.iter().map(|&i| (i + 1).clamp(0, 255) as u8).collect();
        PackedByteArray::from(out.as_slice())
    }

    /// Water mask: 1 where `water` is non-zero or the ground lies below `sea`, else 0.
    #[func]
    fn wet_mask(heights: PackedFloat32Array, water: PackedByteArray, sea: f32) -> PackedByteArray {
        let w = water.as_slice();
        let out: Vec<u8> = heights
            .as_slice()
            .iter()
            .enumerate()
            .map(|(i, &h)| u8::from(h < sea || w.get(i).is_some_and(|&b| b != 0)))
            .collect();
        PackedByteArray::from(out.as_slice())
    }

    /// Smallest cell rect holding all cells where `a` and `b` differ; size 0 if equal.
    #[func]
    fn diff_rect(a: PackedFloat32Array, b: PackedFloat32Array, cols: i32) -> Rect2i {
        match grid::diff_rect(a.as_slice(), b.as_slice(), cols) {
            Some(r) => Rect2i::new(Vector2i::new(r.x0, r.z0), Vector2i::new(r.w(), r.h())),
            None => Rect2i::default(),
        }
    }
}
