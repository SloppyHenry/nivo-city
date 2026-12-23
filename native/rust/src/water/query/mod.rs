//! One water lookup for everything that moves (figure, car, pet; client and server): at a
//! point the water level, the ground below, the depth and the flow. Covers the rivers, lakes
//! and structures of the map editor (counterpart of `HeightField.water_height_at` and
//! `bed_height_at`) and the flat city water of the world map ([`city`]).

pub(crate) mod city;
mod native;
#[cfg(test)]
mod tests;

use super::bed;
use super::grid::Grid;
use super::river::{RiverPoint, SEA};
use super::works::shape::{self, Work};
use std::collections::HashMap;

/// Flow in m/s on a map river per m of level drop per m, its limits.
const FLOW_PER_SLOPE: f32 = 40.0;
const FLOW_BASE: f32 = 0.35;
const FLOW_MAX: f32 = 2.0;
/// The drawn band of a river reaches this many half widths from its line, under the banks
/// (`WaterMesh.ACROSS`): where the ground there is dug out below the level, e.g. in front of a
/// shore wall, the water shows and counts.
const SPILL: f32 = 1.35;

/// Water at a point. `level` is NAN on dry land; `bed` is always the ground there.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Sample {
    pub level: f32,
    pub bed: f32,
    pub flow: (f32, f32),
}

impl Sample {
    pub fn dry(bed: f32) -> Self {
        Sample {
            level: f32::NAN,
            bed,
            flow: (0.0, 0.0),
        }
    }

    pub fn wet(&self) -> bool {
        !self.level.is_nan()
    }

    /// Water depth above the ground, 0 on land.
    pub fn depth(&self) -> f32 {
        if self.wet() {
            (self.level - self.bed).max(0.0)
        } else {
            0.0
        }
    }
}

/// Height grid of a map with its water cells.
#[derive(Default)]
pub struct Field {
    pub heights: Vec<f32>,
    pub water: Vec<u8>,
    pub cols: i32,
    pub rows: i32,
    pub ox: f32,
    pub oz: f32,
    pub cell: f32,
}

impl Field {
    fn grid(&self) -> Option<Grid<'_>> {
        let g = Grid {
            heights: &self.heights,
            cols: self.cols,
            rows: self.rows,
            ox: self.ox,
            oz: self.oz,
            cell: self.cell,
        };
        g.valid().then_some(g)
    }

    fn cell_index(&self, x: f32, z: f32) -> Option<i32> {
        let ix = ((x - self.ox) / self.cell).floor() as i32;
        let iz = ((z - self.oz) / self.cell).floor() as i32;
        (ix >= 0 && iz >= 0 && ix < self.cols && iz < self.rows).then_some(iz * self.cols + ix)
    }
}

/// Everything the lookup knows. Without a map grid the ground is `flat` (Neontal: 0).
pub struct Scene {
    pub field: Field,
    pub rivers: Vec<Vec<RiverPoint>>,
    boxes: Vec<((f32, f32), (f32, f32))>,
    /// Lake cells (also dam lakes) -> level.
    pub lake_cells: HashMap<i32, f32>,
    pub works: Vec<Work>,
    pub city: city::City,
    pub flat: f32,
}

impl Default for Scene {
    fn default() -> Self {
        Scene {
            field: Field::default(),
            rivers: Vec::new(),
            boxes: Vec::new(),
            lake_cells: HashMap::new(),
            works: Vec::new(),
            city: city::City::default(),
            flat: 0.0,
        }
    }
}

impl Scene {
    pub fn set_rivers(&mut self, rivers: Vec<Vec<RiverPoint>>) {
        self.boxes = rivers.iter().map(|r| river_box(r)).collect();
        self.rivers = rivers;
    }

    /// Water at (x, z).
    pub fn sample(&self, x: f32, z: f32) -> Sample {
        if let Some(h) = self.city.at(x, z) {
            return Sample {
                level: h.level,
                bed: h.bed,
                flow: h.flow,
            };
        }
        let Some(g) = self.field.grid() else {
            return Sample::dry(self.flat);
        };
        let bed = self.bed(&g, x, z);
        if let Some(lv) = self.basin_level(x, z) {
            return Sample {
                level: lv,
                bed,
                flow: (0.0, 0.0),
            };
        }
        let cell = self.field.cell_index(x, z);
        if let Some(lv) = self.lake_level(cell, bed) {
            return Sample {
                level: lv,
                bed: bed.min(lv),
                flow: (0.0, 0.0),
            };
        }
        if let Some((lv, flow)) = self.river_level(x, z, bed) {
            return Sample {
                level: lv,
                bed,
                flow,
            };
        }
        let painted =
            cell.is_some_and(|c| self.field.water.get(c as usize).is_some_and(|w| *w != 0));
        if painted || g.height_at(x, z) < SEA {
            return Sample {
                level: SEA,
                bed: bed.min(SEA),
                flow: (0.0, 0.0),
            };
        }
        Sample::dry(bed)
    }

    /// Ground as the fine terrain mesh shows it: river beds carved in, structures applied.
    fn bed(&self, g: &Grid, x: f32, z: f32) -> f32 {
        let nat = g.height_at(x, z);
        let mut h = [nat];
        let mut best = f32::INFINITY;
        for (r, b) in self.rivers.iter().zip(&self.boxes) {
            if !in_box(b, x, z) {
                continue;
            }
            if let Some(n) = bed::nearest(r, x, z) {
                let rel = n.d / (n.half + bed::bank(n.half));
                if rel < 1.0 && rel < best {
                    best = rel;
                    h[0] = bed::profile(nat, n.d, n.half, n.depth, n.level);
                }
            }
        }
        if !self.works.is_empty() {
            shape::carve(&self.works, &mut h, 1, (x, z), 1.0);
        }
        h[0]
    }

    fn basin_level(&self, x: f32, z: f32) -> Option<f32> {
        self.works
            .iter()
            .find(|w| w.kind == shape::BASIN && shape::inside(&w.pts, x, z))
            .map(|w| w.level)
    }

    /// Level of the lake in `cell`, or of one next to it whose sheet (drawn one cell wider) lies
    /// over the ground `bed`.
    fn lake_level(&self, cell: Option<i32>, bed: f32) -> Option<f32> {
        let c = cell?;
        if self.lake_cells.is_empty() {
            return None;
        }
        if let Some(lv) = self.lake_cells.get(&c) {
            return Some(*lv);
        }
        let (cols, rows) = (self.field.cols, self.field.rows);
        let (ix, iz) = (c % cols, c / cols);
        let mut best: Option<f32> = None;
        for k in (iz - 1).max(0)..=(iz + 1).min(rows - 1) {
            for i in (ix - 1).max(0)..=(ix + 1).min(cols - 1) {
                if let Some(lv) = self.lake_cells.get(&(k * cols + i))
                    && bed < *lv
                    && best.is_none_or(|b| *lv > b)
                {
                    best = Some(*lv);
                }
            }
        }
        best
    }

    /// Level and flow of the map river covering (x, z), where the ground is `bed`.
    fn river_level(&self, x: f32, z: f32, bed: f32) -> Option<(f32, (f32, f32))> {
        for (r, b) in self.rivers.iter().zip(&self.boxes) {
            if !in_box(b, x, z) {
                continue;
            }
            if let Some((n, dir, slope)) = nearest_flow(r, x, z)
                && (n.d <= n.half || (n.d <= n.half * SPILL && bed < n.level))
            {
                let rel = (n.d / n.half.max(1e-3)).min(1.0);
                let speed = (FLOW_BASE + slope * FLOW_PER_SLOPE).min(FLOW_MAX) * (1.0 - rel * rel);
                return Some((n.level, (dir.0 * speed, dir.1 * speed)));
            }
        }
        None
    }
}

fn river_box(r: &[RiverPoint]) -> ((f32, f32), (f32, f32)) {
    let mut lo = (f32::INFINITY, f32::INFINITY);
    let mut hi = (f32::NEG_INFINITY, f32::NEG_INFINITY);
    for p in r {
        let m = p.width * 0.5 + bed::bank(p.width * 0.5);
        lo = (lo.0.min(p.x - m), lo.1.min(p.z - m));
        hi = (hi.0.max(p.x + m), hi.1.max(p.z + m));
    }
    (lo, hi)
}

fn in_box(b: &((f32, f32), (f32, f32)), x: f32, z: f32) -> bool {
    x >= b.0.0 && x <= b.1.0 && z >= b.0.1 && z <= b.1.1
}

/// Nearest place of river `r` with the flow direction (downstream) and the level slope there.
fn nearest_flow(r: &[RiverPoint], x: f32, z: f32) -> Option<(bed::Near, (f32, f32), f32)> {
    let n = bed::nearest(r, x, z)?;
    let mut best = (f32::INFINITY, (0.0, 0.0), 0.0);
    for w in r.windows(2) {
        let a = (w[0].x, w[0].z, 0.0);
        let b = (w[1].x, w[1].z, 0.0);
        let (d, _) = city::seg_dist(a, b, x, z);
        if d < best.0 {
            let len = ((b.0 - a.0).powi(2) + (b.1 - a.1).powi(2)).sqrt().max(1e-3);
            let slope = ((w[0].level - w[1].level) / len).max(0.0);
            best = (d, ((b.0 - a.0) / len, (b.1 - a.1) / len), slope);
        }
    }
    Some((n, best.1, best.2))
}

/// Mask `m` (`c` x `r`) grown by one cell in all eight directions.
/// Coarse tiles of `per` × `per` cells of mask `m` (`c` × `r`): 1 where any cell is set.
pub fn tiles(m: &[u8], c: usize, r: usize, per: usize) -> Vec<u8> {
    let per = per.max(1);
    let (tc, tr) = (c.div_ceil(per), r.div_ceil(per));
    let mut out = vec![0u8; tc * tr];
    for k in 0..r {
        for j in 0..c {
            if m[k * c + j] != 0 {
                out[(k / per) * tc + j / per] = 1;
            }
        }
    }
    out
}

pub fn grow(m: &[u8], c: usize, r: usize) -> Vec<u8> {
    let mut out = m.to_vec();
    for k in 0..r {
        for j in 0..c {
            if m[k * c + j] == 0 {
                continue;
            }
            for dk in k.saturating_sub(1)..=(k + 1).min(r - 1) {
                for dj in j.saturating_sub(1)..=(j + 1).min(c - 1) {
                    out[dk * c + dj] = 1;
                }
            }
        }
    }
    out
}
