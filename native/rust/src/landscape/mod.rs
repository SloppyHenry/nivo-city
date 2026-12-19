//! `LandscapeNative`: landscape generator of the map editor (dialog "Landschaft erzeugen").
//! Template and sliders shape a relief with a flat town core, erosion carves it, the water
//! finds its way into rivers and lakes (objects of the water tool). Pure stages in the
//! submodules; this file converts the Godot types. Stages: [`LandscapeNative::shape`],
//! [`LandscapeNative::erode`] (`passes()` times), [`LandscapeNative::water`];
//! [`LandscapeNative::preview`] runs all of them on a coarse grid.

mod canal;
mod course;
mod erode;
mod flow;
mod lakes;
mod noise;
mod params;
mod pipeline;
mod relief;
mod rivers;
mod soil;
#[cfg(test)]
mod tests;
mod town;

use crate::terrain_tools::grid::Field;
use crate::water::river::RiverPoint;
use godot::prelude::*;
use params::Params;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct LandscapeNative;

fn field(grid: Vector2i, origin: Vector2, cell: f32, limits: Vector2) -> Field {
    Field {
        cols: grid.x,
        rows: grid.y,
        ox: origin.x,
        oz: origin.y,
        cell,
        lo: limits.x,
        hi: limits.y,
    }
}

fn pack(r: &[RiverPoint]) -> PackedFloat32Array {
    let v: Vec<f32> = r
        .iter()
        .flat_map(|p| [p.x, p.z, p.width, p.depth, p.level])
        .collect();
    PackedFloat32Array::from(v.as_slice())
}

/// Everything at once (preview, tests): heights and water.
pub(crate) fn run(
    f: &Field,
    p: &Params,
    keep: &[u8],
    ground: &[f32],
) -> (Vec<f32>, pipeline::Output) {
    let base = pipeline::shape(f, p, keep, ground);
    let mut h = base.clone();
    for k in 0..erode::PASSES {
        pipeline::erode(&mut h, &base, f, p, keep, k);
    }
    let out = pipeline::water(&h, f, p, keep);
    (h, out)
}

fn water_dict(out: &pipeline::Output, f: &Field) -> VarDictionary {
    let mut rivers: Array<PackedFloat32Array> = Array::new();
    let mut ends = Vec::new();
    for (pts, end) in &out.rivers {
        rivers.push(&pack(pts));
        ends.push(*end as i32);
    }
    let mut lakes: Array<VarDictionary> = Array::new();
    for l in &out.lakes {
        let mut d = VarDictionary::new();
        d.set("punkt", Vector2::new(l.seed.0, l.seed.1));
        d.set("pegel", l.level);
        d.set("zellen", &PackedInt32Array::from(l.cells.as_slice()));
        d.set("gesenkt", l.lowered);
        lakes.push(&d);
    }
    let mut d = VarDictionary::new();
    d.set("fluesse", &rivers);
    d.set("enden", &PackedInt32Array::from(ends.as_slice()));
    d.set("seen", &lakes);
    d.set("wasser", &PackedByteArray::from(out.water.as_slice()));
    d.set("boden", &PackedByteArray::from(out.soil.as_slice()));
    d.set("raster", Vector2i::new(f.cols, f.rows));
    d
}

#[godot_api]
impl LandscapeNative {
    /// Number of erosion passes (progress steps between shape and water).
    #[func]
    fn passes() -> i32 {
        erode::PASSES as i32
    }

    /// Floats in the packed settings (`LandscapeParams.pack`).
    #[func]
    fn param_count() -> i32 {
        params::COUNT as i32
    }

    /// Relief with the flat town core; `keep` = 1 street, 2 house per cell. The core keeps
    /// the present height (`current`) of the kept cells.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn shape(
        params: PackedFloat32Array,
        grid: Vector2i,
        origin: Vector2,
        cell: f32,
        limits: Vector2,
        keep: PackedByteArray,
        current: PackedFloat32Array,
    ) -> PackedFloat32Array {
        let f = field(grid, origin, cell, limits);
        let p = Params::from_slice(params.as_slice());
        let h = pipeline::shape(&f, &p, keep.as_slice(), current.as_slice());
        PackedFloat32Array::from(h.as_slice())
    }

    /// Erosion pass `pass` on `heights`; `base` = result of [`Self::shape`].
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn erode(
        heights: PackedFloat32Array,
        base: PackedFloat32Array,
        params: PackedFloat32Array,
        grid: Vector2i,
        origin: Vector2,
        cell: f32,
        limits: Vector2,
        keep: PackedByteArray,
        pass: i32,
    ) -> PackedFloat32Array {
        let f = field(grid, origin, cell, limits);
        let p = Params::from_slice(params.as_slice());
        let mut h = heights.to_vec();
        if f.fits(h.len()) && base.len() == h.len() {
            pipeline::erode(
                &mut h,
                base.as_slice(),
                &f,
                &p,
                keep.as_slice(),
                pass.max(0) as usize,
            );
        }
        PackedFloat32Array::from(h.as_slice())
    }

    /// Water and ground on the final heights: {"fluesse": [packed rivers], "enden": end per
    /// river (0 edge, 1 sea, 2 lake, 3 river), "seen": [{"punkt", "pegel", "zellen"}],
    /// "wasser", "boden": per cell}.
    #[func]
    fn water(
        heights: PackedFloat32Array,
        params: PackedFloat32Array,
        grid: Vector2i,
        origin: Vector2,
        cell: f32,
        limits: Vector2,
        keep: PackedByteArray,
    ) -> VarDictionary {
        let f = field(grid, origin, cell, limits);
        let p = Params::from_slice(params.as_slice());
        if !f.fits(heights.len()) {
            return VarDictionary::new();
        }
        let out = pipeline::water(heights.as_slice(), &f, &p, keep.as_slice());
        water_dict(&out, &f)
    }

    /// Whole run on a grid of at most `size` cells per side (dialog preview): like
    /// [`Self::water`] plus "hoehen", "zelle" (cell edge of the coarse grid) and "ursprung";
    /// `current` = present heights of the full grid (core height).
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn preview(
        params: PackedFloat32Array,
        grid: Vector2i,
        origin: Vector2,
        cell: f32,
        limits: Vector2,
        keep: PackedByteArray,
        current: PackedFloat32Array,
        size: i32,
    ) -> VarDictionary {
        let k = ((grid.x.max(grid.y) as f32 / size.max(8) as f32).ceil() as i32).max(1);
        let coarse = Vector2i::new((grid.x + k - 1) / k, (grid.y + k - 1) / k);
        let f = field(coarse, origin, cell * k as f32, limits);
        let mut ck = vec![0u8; f.len()];
        for (i, v) in keep.as_slice().iter().enumerate() {
            let (x, z) = ((i as i32) % grid.x.max(1), (i as i32) / grid.x.max(1));
            if *v != 0 && z / k < coarse.y {
                ck[f.idx(x / k, z / k)] |= v;
            }
        }
        let mut cg = vec![0.0f32; f.len()];
        let full = current.as_slice();
        if full.len() == (grid.x * grid.y).max(0) as usize {
            for (i, v) in cg.iter_mut().enumerate() {
                let (x, z) = ((i as i32) % coarse.x * k, (i as i32) / coarse.x * k);
                *v = full[(z.min(grid.y - 1) * grid.x + x.min(grid.x - 1)) as usize];
            }
        }
        let p = Params::from_slice(params.as_slice());
        let (h, out) = run(&f, &p, &ck, &cg);
        let mut d = water_dict(&out, &f);
        d.set("hoehen", &PackedFloat32Array::from(h.as_slice()));
        d.set("zelle", f.cell);
        d.set("ursprung", origin);
        d
    }
}
