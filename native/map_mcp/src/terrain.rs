//! Height grid `gelaende` (`HeightField` in the game) with its water: sea cells, rivers and
//! lakes. Reading and writing the file form is in `terrain_codec`.

use crate::map_check::water::Water;
use crate::water::grid::Grid;
use crate::water::{lake, river::RiverPoint};
use serde_json::{Map as JMap, Value};

pub const CELL: f32 = 8.0;
pub const MIN_HEIGHT: f32 = -8.0;
pub const MAX_HEIGHT: f32 = 300.0;
pub const MAX_CELLS: usize = 1_000_000;
/// Most cells one lake may fill (`WaterSet` in the game).
pub const LAKE_CELLS: usize = 40_000;

#[derive(Clone)]
pub struct Terrain {
    pub ox: f32,
    pub oz: f32,
    pub cell: f32,
    pub cols: usize,
    pub rows: usize,
    pub heights: Vec<f32>,
    pub water: Vec<u8>,
    pub soil: Vec<u8>,
    pub rivers: Vec<Vec<RiverPoint>>,
    /// Lakes as stored: seed point and level.
    pub lakes: Vec<([f32; 2], f32)>,
    /// Further keys of `gelaende` in file form (`wasserbau`, see `shore`), unknown ones as read.
    pub rest: JMap<String, Value>,
}

impl Terrain {
    /// Flat grid over the rectangle (x0, z0, x1, z1), like `HeightField.create`.
    pub fn create(r: [f32; 4], cell: f32) -> Result<Terrain, String> {
        let cols = (((r[2] - r[0]) / cell).ceil() as usize).max(2);
        let rows = (((r[3] - r[1]) / cell).ceil() as usize).max(2);
        if cols * rows > MAX_CELLS {
            return Err(format!("terrain grid too large ({cols} x {rows} cells)"));
        }
        let n = cols * rows;
        Ok(Terrain {
            ox: r[0],
            oz: r[1],
            cell,
            cols,
            rows,
            heights: vec![0.0; n],
            water: vec![0; n],
            soil: vec![0; n],
            rivers: Vec::new(),
            lakes: Vec::new(),
            rest: JMap::new(),
        })
    }

    /// `true` as long as nothing was painted (the game then leaves `gelaende` out).
    pub fn is_flat(&self) -> bool {
        self.heights.iter().all(|h| *h == 0.0)
            && self.water.iter().all(|w| *w == 0)
            && self.soil.iter().all(|s| *s == 0)
            && self.rivers.is_empty()
            && self.lakes.is_empty()
            && self.rest.is_empty()
    }

    pub fn grid(&self) -> Grid<'_> {
        Grid {
            heights: &self.heights,
            cols: self.cols as i32,
            rows: self.rows as i32,
            ox: self.ox,
            oz: self.oz,
            cell: self.cell,
        }
    }

    pub fn field(&self) -> crate::terrain_tools::grid::Field {
        crate::terrain_tools::grid::Field {
            cols: self.cols as i32,
            rows: self.rows as i32,
            ox: self.ox,
            oz: self.oz,
            cell: self.cell,
            lo: MIN_HEIGHT,
            hi: MAX_HEIGHT,
        }
    }

    /// Natural ground at (x, z), bilinear like `HeightField.height_at`.
    pub fn height_at(&self, x: f32, z: f32) -> f32 {
        self.grid().height_at(x, z)
    }

    /// Water view with the game's answers (`HeightField.is_water_at` / `water_height_at`):
    /// sea cells, lakes (filled from `hoehe` like on load) and rivers.
    pub fn water_view(&self, canal: Option<[f32; 4]>) -> Water {
        let n = self.cols * self.rows;
        let mut w = Water {
            ox: self.ox,
            oz: self.oz,
            cell: self.cell,
            cols: self.cols,
            rows: self.rows,
            heights: self.heights.clone(),
            levels: vec![f32::NAN; n],
            rivers: self.rivers.clone(),
            boxes: Vec::new(),
            canal,
        };
        for (i, m) in self.water.iter().enumerate() {
            if *m != 0 {
                w.levels[i] = crate::map_check::water::SEA_LEVEL;
            }
        }
        for (cells, lv) in self.lake_cells() {
            for c in cells {
                if let Some(l) = w.levels.get_mut(c as usize) {
                    *l = lv;
                }
            }
        }
        for (cells, lv) in crate::shore::lakes(self) {
            for c in cells {
                if let Some(l) = w.levels.get_mut(c as usize) {
                    *l = lv;
                }
            }
        }
        w.index();
        w
    }

    /// Cells and level of every lake, filled as the game does on load.
    pub fn lake_cells(&self) -> Vec<(Vec<i32>, f32)> {
        let g = self.grid();
        self.lakes
            .iter()
            .map(|(p, lv)| {
                let (cx, cz) = g.cell_of(p[0], p[1]);
                lake::fill(&g, (cx, cz), *lv, LAKE_CELLS)
            })
            .collect()
    }

    pub fn center(&self, i: usize) -> (f32, f32) {
        let (cx, cz) = (i % self.cols, i / self.cols);
        (
            self.ox + (cx as f32 + 0.5) * self.cell,
            self.oz + (cz as f32 + 0.5) * self.cell,
        )
    }
}
