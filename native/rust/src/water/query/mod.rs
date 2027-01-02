//! One water lookup for everything that moves (figure, car, pet; client and server): at a
//! point the water level, the ground below, the depth and the flow. Covers the rivers, lakes
//! and structures of the map editor (counterpart of `HeightField.water_height_at` and
//! `bed_height_at`) and the flat city water of the world map ([`city`]).

pub(crate) mod city;
pub(crate) mod harbour;
#[cfg(test)]
mod harbour_tests;
pub(crate) mod native;
pub(crate) mod sea;
#[cfg(test)]
mod sea_tests;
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

/// The ground of a map is drawn this much below its height (`TerrainMesh.SINK`).
const SINK: f32 = 0.25;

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
    /// Harbour basins of the map in the city water.
    pub harbours: harbour::Harbours,
    pub flat: f32,
    /// The city water counts below the ground of the map too (its own bed is built that way).
    pub covered: bool,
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
            harbours: harbour::Harbours::default(),
            flat: 0.0,
            covered: false,
        }
    }
}

impl Scene {
    pub fn set_rivers(&mut self, rivers: Vec<Vec<RiverPoint>>) {
        self.boxes = rivers.iter().map(|r| river_box(r)).collect();
        self.rivers = rivers;
    }

    /// Water at (x, z). The land a quay or dam holds up is dry, whatever the coarse grid has there.
    pub fn sample(&self, x: f32, z: f32) -> Sample {
        let s = self.sample_open(x, z);
        if self.works.is_empty() || !s.wet() {
            return s;
        }
        let Some(g) = self.field.grid() else {
            return s;
        };
        let bed = self.bed(&g, x, z);
        let held = bed > s.level + 0.05 && bed > g.height_at(x, z) + 0.05;
        if held { Sample::dry(bed) } else { s }
    }

    fn sample_open(&self, x: f32, z: f32) -> Sample {
        if let Some(h) = self.city_over(x, z) {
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
        // Real hits first; the drawn rims only where nothing else holds water, so a dam lake
        // never lifts the river below it and a high river never wins inside a lower one.
        let still = |lv: f32| Sample {
            level: lv,
            bed: bed.min(lv),
            flow: (0.0, 0.0),
        };
        let cell = self.field.cell_index(x, z);
        if let Some(lv) = cell.and_then(|c| self.lake_cells.get(&c)) {
            return still(*lv);
        }
        if let Some((level, flow)) = self.river_level(x, z) {
            return Sample { level, bed, flow };
        }
        if self.painted(x, z) {
            return still(SEA);
        }
        if let Some(lv) = self.rim_level(x, z, bed) {
            return still(lv);
        }
        // Right at a quay the grid may still be land where the water in front is dredged.
        if g.height_at(x, z) < SEA || (!self.works.is_empty() && bed < SEA) {
            return still(SEA);
        }
        Sample::dry(bed)
    }

    /// City water that is seen at (x, z): the ground of the map does not lie over it, nor does the
    /// map have painted water of its own there or in the next cell, whose sheet reaches up to the
    /// bank on another level (a harbour basin belongs to the city water).
    fn city_over(&self, x: f32, z: f32) -> Option<city::Hit> {
        let h = self.city_at(x, z)?;
        let painted = !self.covered && self.painted_near(x, z) && !self.harbours.holds(x, z);
        (!painted && !self.below_ground(x, z, h.level)).then_some(h)
    }

    fn painted(&self, x: f32, z: f32) -> bool {
        let cell = self.field.cell_index(x, z);
        cell.is_some_and(|c| self.field.water.get(c as usize).is_some_and(|w| *w != 0))
    }

    /// Painted water in the cell of (x, z) or one of its eight neighbours.
    fn painted_near(&self, x: f32, z: f32) -> bool {
        let f = &self.field;
        let Some(c) = f.cell_index(x, z) else {
            return false;
        };
        let (ix, iz) = (c % f.cols, c / f.cols);
        ((iz - 1).max(0)..=(iz + 1).min(f.rows - 1)).any(|k| {
            ((ix - 1).max(0)..=(ix + 1).min(f.cols - 1)).any(|i| {
                f.water
                    .get((k * f.cols + i) as usize)
                    .is_some_and(|w| *w != 0)
            })
        })
    }

    /// City water with the harbour basins of the map; without them if `covered` (what the world
    /// map draws must not depend on the map in use).
    fn city_at(&self, x: f32, z: f32) -> Option<city::Hit> {
        let hit = self.city.at(x, z);
        if self.covered {
            return hit;
        }
        self.harbours.over(hit, x, z)
    }

    /// The city water has one flat level and knows no hills: where the ground of the map is
    /// drawn over `level`, there is land (or the water of the map).
    fn below_ground(&self, x: f32, z: f32, level: f32) -> bool {
        !self.covered
            && self
                .field
                .grid()
                .is_some_and(|g| g.height_at(x, z) - SINK > level)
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

    /// Level and flow of the map river covering (x, z).
    fn river_level(&self, x: f32, z: f32) -> Option<(f32, (f32, f32))> {
        for (r, b) in self.rivers.iter().zip(&self.boxes) {
            if !in_box(b, x, z) {
                continue;
            }
            if let Some((n, dir, slope)) = nearest_flow(r, x, z)
                && n.d <= n.half
            {
                let rel = n.d / n.half.max(1e-3);
                let speed = (FLOW_BASE + slope * FLOW_PER_SLOPE).min(FLOW_MAX) * (1.0 - rel * rel);
                return Some((n.level, (dir.0 * speed, dir.1 * speed)));
            }
        }
        None
    }

    /// Level of the drawn rim (still water) over the ground `bed` at (x, z): the nearest river
    /// band ([`SPILL`]), otherwise the sheet of a lake in the next cell.
    fn rim_level(&self, x: f32, z: f32, bed: f32) -> Option<f32> {
        let river = self
            .rivers
            .iter()
            .zip(&self.boxes)
            .filter(|(_, b)| in_box(b, x, z))
            .filter_map(|(r, _)| bed::nearest(r, x, z))
            .filter(|n| n.d <= n.half * SPILL && bed < n.level)
            .min_by(|a, b| (a.d - a.half).total_cmp(&(b.d - b.half)));
        match river {
            Some(n) => Some(n.level),
            None => self.lake_rim(x, z, bed),
        }
    }

    /// Highest level of the lakes one cell around (x, z) that lie over the ground `bed`, on
    /// this side of dams and walls.
    fn lake_rim(&self, x: f32, z: f32, bed: f32) -> Option<f32> {
        let f = &self.field;
        let c = f.cell_index(x, z)?;
        if self.lake_cells.is_empty() {
            return None;
        }
        let (ix, iz) = (c % f.cols, c / f.cols);
        let mut best: Option<f32> = None;
        for k in (iz - 1).max(0)..=(iz + 1).min(f.rows - 1) {
            for i in (ix - 1).max(0)..=(ix + 1).min(f.cols - 1) {
                let Some(lv) = self.lake_cells.get(&(k * f.cols + i)) else {
                    continue;
                };
                let mid = (
                    f.ox + (i as f32 + 0.5) * f.cell,
                    f.oz + (k as f32 + 0.5) * f.cell,
                );
                if bed < *lv && best.is_none_or(|b| *lv > b) && !self.walled_off(mid, (x, z)) {
                    best = Some(*lv);
                }
            }
        }
        best
    }

    /// true if a dam or a shore wall runs between `a` and `b`.
    fn walled_off(&self, a: (f32, f32), b: (f32, f32)) -> bool {
        self.works
            .iter()
            .filter(|w| w.kind != shape::BASIN)
            .any(|w| w.pts.windows(2).any(|s| crosses(a, b, s[0], s[1])))
    }
}

/// true if the segments `a`–`b` and `c`–`d` cross.
fn crosses(a: (f32, f32), b: (f32, f32), c: (f32, f32), d: (f32, f32)) -> bool {
    let side = |p: (f32, f32), q: (f32, f32), r: (f32, f32)| {
        (q.0 - p.0) * (r.1 - p.1) - (q.1 - p.1) * (r.0 - p.0) > 0.0
    };
    side(a, b, c) != side(a, b, d) && side(c, d, a) != side(c, d, b)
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
