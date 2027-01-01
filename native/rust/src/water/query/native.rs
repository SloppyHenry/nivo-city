//! GDScript side of the lookup (`WaterQuery` in `src/world/terrain/water/`).

use super::city::{City, CityLake, CityRiver, depth_for};
use super::harbour::{Harbour, Harbours};
use super::sea::Cells;
use super::{Field, Sample, Scene};
use crate::water::unpack;
use crate::water::works::decode;
use godot::prelude::*;

/// Floats per sample in the packed results: level, bed, depth, flow x, flow z.
pub const SAMPLE: usize = 5;

/// A water lookup filled once per map (or city) and asked many times per frame.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct WaterQueryNative {
    scene: Scene,
}

impl WaterQueryNative {
    pub(crate) fn scene(&self) -> &Scene {
        &self.scene
    }
}

#[godot_api]
impl WaterQueryNative {
    /// Height grid `heights` (`size`, `origin`, `cell`) with its painted water cells `water`.
    #[func]
    fn set_field(
        &mut self,
        heights: PackedFloat32Array,
        water: PackedByteArray,
        size: Vector2i,
        origin: Vector2,
        cell: f32,
    ) {
        self.scene.field = Field {
            heights: heights.to_vec(),
            water: water.to_vec(),
            cols: size.x,
            rows: size.y,
            ox: origin.x,
            oz: origin.y,
            cell,
        };
    }

    /// Map rivers, packed as in `WaterNative.river_build`.
    #[func]
    fn set_rivers(&mut self, rivers: Array<PackedFloat32Array>) {
        let rs = rivers.iter_shared().map(|r| unpack(r.as_slice())).collect();
        self.scene.set_rivers(rs);
    }

    /// Lake cells (grid indices) and their levels; dam lakes too.
    #[func]
    fn set_lakes(&mut self, cells: PackedInt32Array, levels: PackedFloat32Array) {
        self.scene.lake_cells = cells
            .as_slice()
            .iter()
            .zip(levels.as_slice())
            .map(|(c, l)| (*c, *l))
            .collect();
    }

    /// Water structures, packed as in `WaterWorks.packed`.
    #[func]
    fn set_works(&mut self, works: Array<PackedFloat32Array>) {
        self.scene.works = works
            .iter_shared()
            .filter_map(|p| decode(p.as_slice()))
            .collect();
    }

    /// City water of the world map: river lines (x, natural height, z) with their `widths`,
    /// lake outlines (xz), all at `level`; `edge` is the bed height at the shore.
    #[func]
    fn set_city(
        &mut self,
        rivers: Array<PackedVector3Array>,
        widths: PackedFloat32Array,
        lakes: Array<PackedVector2Array>,
        level: f32,
        edge: f32,
    ) {
        let ws = widths.as_slice();
        let rs = rivers
            .iter_shared()
            .enumerate()
            .map(|(i, r)| {
                let w = ws.get(i).copied().unwrap_or(8.0);
                CityRiver {
                    pts: r.as_slice().iter().map(|p| (p.x, p.z, p.y)).collect(),
                    half: w * 0.5,
                    depth: depth_for(w),
                }
            })
            .collect();
        let ls = lakes
            .iter_shared()
            .map(|l| CityLake::new(l.as_slice().iter().map(|p| (p.x, p.y)).collect(), 4.0))
            .collect();
        self.scene.city = City::new(rs, ls, level, edge);
    }

    /// Harbour basins of the map in the city water: outlines (xz) with their `depths` below
    /// `level`, the level of the city water.
    #[func]
    fn set_harbours(
        &mut self,
        outlines: Array<PackedVector2Array>,
        depths: PackedFloat32Array,
        level: f32,
    ) {
        let list = outlines
            .iter_shared()
            .zip(depths.as_slice())
            .map(|(o, d)| Harbour::new(o.as_slice().iter().map(|p| (p.x, p.y)).collect(), *d))
            .collect();
        self.scene.harbours = Harbours { list, level };
    }

    /// Ground of a map without a grid.
    #[func]
    fn set_flat(&mut self, y: f32) {
        self.scene.flat = y;
    }

    /// [level (NAN = dry), bed, depth, flow x, flow z] at `p` (xz).
    #[func]
    fn sample(&self, p: Vector2) -> PackedFloat32Array {
        PackedFloat32Array::from(pack(self.scene.sample(p.x, p.y)).as_slice())
    }

    /// [`Self::sample`] for every point of `ps`, [`SAMPLE`] floats each.
    #[func]
    fn sample_many(&self, ps: PackedVector2Array) -> PackedFloat32Array {
        let v: Vec<f32> = ps
            .as_slice()
            .iter()
            .flat_map(|p| pack(self.scene.sample(p.x, p.y)))
            .collect();
        PackedFloat32Array::from(v.as_slice())
    }

    /// Bed of every packed sample ([`Self::sample_many`]) whose surface is the city water at
    /// `level`, NaN for all others; empty if there is none.
    #[func]
    fn city_beds(samples: PackedFloat32Array, level: f32) -> PackedFloat32Array {
        let beds = city_beds(samples.as_slice(), level);
        PackedFloat32Array::from(beds.as_slice())
    }

    /// Grid `cols` x `rows` of `cell` m from `origin`: 1 where the water is deeper than the
    /// ground `below` (center sample), grown by one cell so a coarse mask never shows land
    /// over a deep bed.
    #[func]
    fn deep_mask(
        &self,
        origin: Vector2,
        cell: f32,
        cols: i32,
        rows: i32,
        below: f32,
    ) -> PackedByteArray {
        let (c, r) = (cols.max(0) as usize, rows.max(0) as usize);
        let mut deep = vec![0u8; c * r];
        for k in 0..r {
            for j in 0..c {
                let x = origin.x + (j as f32 + 0.5) * cell;
                let z = origin.y + (k as f32 + 0.5) * cell;
                let s = self.scene.sample(x, z);
                if s.wet() && s.bed < below {
                    deep[k * c + j] = 1;
                }
            }
        }
        PackedByteArray::from(super::grow(&deep, c, r).as_slice())
    }

    /// Wet cells of a grid (1 = water), as they are: the city map draws its shores from them.
    #[func]
    fn wet_mask(&self, origin: Vector2, cell: f32, cols: i32, rows: i32) -> PackedByteArray {
        let (c, r) = (cols.max(0) as usize, rows.max(0) as usize);
        (0..c * r)
            .map(|i| {
                let x = origin.x + ((i % c) as f32 + 0.5) * cell;
                let z = origin.y + ((i / c) as f32 + 0.5) * cell;
                u8::from(self.scene.sample(x, z).wet())
            })
            .collect()
    }

    /// Tiles of `per` × `per` cells of a [`Self::deep_mask`] result with any hole (1 byte each,
    /// row by row): the ground keeps its cheap material outside them.
    #[func]
    fn mask_tiles(mask: PackedByteArray, cols: i32, rows: i32, per: i32) -> PackedByteArray {
        let (c, r) = (cols.max(0) as usize, rows.max(0) as usize);
        if mask.len() != c * r {
            return PackedByteArray::new();
        }
        let t = super::tiles(mask.as_slice(), c, r, per.max(1) as usize);
        PackedByteArray::from(t.as_slice())
    }

    /// Mask of 0 and 1 (`cols` x `rows`, row by row) grown by one cell in all directions.
    #[func]
    fn grown(mask: PackedByteArray, cols: i32, rows: i32) -> PackedByteArray {
        let (c, r) = (cols.max(0) as usize, rows.max(0) as usize);
        if mask.len() != c * r {
            return mask;
        }
        PackedByteArray::from(super::grow(mask.as_slice(), c, r).as_slice())
    }

    /// City water below the ground of the map counts (true) or is land (false, the default).
    #[func]
    fn set_covered(&mut self, on: bool) {
        self.scene.covered = on;
    }

    /// Surface of the sea in the map cells `cells` at height `y`: [triangles of the wet cells,
    /// triangles of the strip under the banks, one place per part of `spot` cells].
    #[func]
    fn sea_sheet(&self, cells: Rect2i, y: f32, spot: i32) -> Array<PackedVector3Array> {
        let f = &self.scene.field;
        let (p, q) = (cells.position, cells.end());
        let b = self.scene.sea_block(
            Cells {
                x0: p.x,
                z0: p.y,
                x1: q.x,
                z1: q.y,
            },
            spot,
        );
        let at = |ix: i32, iz: i32| {
            Vector3::new(f.ox + ix as f32 * f.cell, y, f.oz + iz as f32 * f.cell)
        };
        let sheet = |list: &[Cells]| -> PackedVector3Array {
            list.iter()
                .flat_map(|c| {
                    quad([
                        at(c.x0, c.z0),
                        at(c.x1, c.z0),
                        at(c.x1, c.z1),
                        at(c.x0, c.z1),
                    ])
                })
                .collect()
        };
        let half = Vector3::new(f.cell * 0.5, 0.0, f.cell * 0.5);
        let spots = b.spots.iter().map(|s| at(s.0, s.1) + half).collect();
        [sheet(&b.open), sheet(&b.bank), spots]
            .into_iter()
            .collect()
    }

    /// Areas outside the map over which the sea at its border goes on, `reach` m far, beginning
    /// `inset` m inside the border.
    #[func]
    fn sea_beyond(&self, reach: f32, inset: f32) -> Array<Rect2> {
        self.scene
            .sea_beyond(reach, inset)
            .iter()
            .map(|r| Rect2::from_position_end(Vector2::new(r[0], r[1]), Vector2::new(r[2], r[3])))
            .collect()
    }

    /// true if anything wet is known.
    #[func]
    fn has_water(&self) -> bool {
        let s = &self.scene;
        !s.city.is_empty()
            || !s.harbours.list.is_empty()
            || !s.rivers.is_empty()
            || !s.lake_cells.is_empty()
            || !s.works.is_empty()
            || s.field.water.iter().any(|w| *w != 0)
            || s.field
                .heights
                .iter()
                .any(|h| *h < crate::water::river::SEA)
    }
}

/// Two triangles of the corners `c` (around), front side up.
fn quad(c: [Vector3; 4]) -> [Vector3; 6] {
    [c[0], c[1], c[2], c[0], c[2], c[3]]
}

fn pack(s: Sample) -> [f32; SAMPLE] {
    [s.level, s.bed, s.depth(), s.flow.0, s.flow.1]
}
fn city_beds(samples: &[f32], level: f32) -> Vec<f32> {
    let beds: Vec<f32> = samples
        .as_chunks::<SAMPLE>()
        .0
        .iter()
        .map(|s| {
            if (s[0] - level).abs() < 0.001 {
                s[1]
            } else {
                f32::NAN
            }
        })
        .collect();
    if beds.iter().all(|b| b.is_nan()) {
        Vec::new()
    } else {
        beds
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn city_beds_keep_only_the_city_level() {
        let dry = [f32::NAN, 1.0, 0.0, 0.0, 0.0];
        let city = [-0.5, -3.0, 2.5, 0.0, 0.0];
        let lake = [4.0, 1.0, 3.0, 0.0, 0.0];
        let beds = city_beds(&[dry, city, lake].concat(), -0.5);
        assert!(beds[0].is_nan() && beds[2].is_nan());
        assert_eq!(beds[1], -3.0);
        assert!(city_beds(&[dry, lake].concat(), -0.5).is_empty());
    }
}
