//! Water and ground for the map check: sea cells of the height field, lake cells with their
//! level, rivers (via `water::bed::nearest`) and the canal band. Same answers as
//! `HeightField.is_water_at` / `water_height_at` in GDScript.

use crate::water::bed;
use crate::water::river::RiverPoint;

/// Global sea level (`HeightField.SEA_LEVEL`).
pub const SEA_LEVEL: f32 = -0.4;

#[derive(Default)]
pub struct Water {
    pub ox: f32,
    pub oz: f32,
    pub cell: f32,
    pub cols: usize,
    pub rows: usize,
    /// Natural ground per cell (empty = flat map at height 0).
    pub heights: Vec<f32>,
    /// Water level per cell; NAN on dry land (sea cells and lakes).
    pub levels: Vec<f32>,
    pub rivers: Vec<Vec<RiverPoint>>,
    /// Bounding box per river incl. banks: x0, z0, x1, z1.
    pub boxes: Vec<[f32; 4]>,
    /// Canal band x0, z0, x1, z1 (None = no canal).
    pub canal: Option<[f32; 4]>,
}

impl Water {
    /// Cell index of (x, z), clamped to the grid; None without a grid.
    fn cell_of(&self, x: f32, z: f32) -> Option<usize> {
        if self.cols == 0 || self.rows == 0 || self.cell <= 0.0 {
            return None;
        }
        let cx = ((x - self.ox) / self.cell).floor() as i64;
        let cz = ((z - self.oz) / self.cell).floor() as i64;
        let cx = cx.clamp(0, self.cols as i64 - 1) as usize;
        let cz = cz.clamp(0, self.rows as i64 - 1) as usize;
        Some(cz * self.cols + cx)
    }

    /// Ground height at (x, z), bilinear like `HeightField.height_at`; 0 without a grid.
    pub fn ground(&self, x: f32, z: f32) -> f32 {
        if self.heights.len() != self.cols * self.rows || self.cols < 2 || self.rows < 2 {
            return 0.0;
        }
        let fx = ((x - self.ox) / self.cell - 0.5).clamp(0.0, (self.cols - 1) as f32);
        let fz = ((z - self.oz) / self.cell - 0.5).clamp(0.0, (self.rows - 1) as f32);
        let (x0, z0) = (fx.floor() as usize, fz.floor() as usize);
        let (x1, z1) = ((x0 + 1).min(self.cols - 1), (z0 + 1).min(self.rows - 1));
        let (tx, tz) = (fx - x0 as f32, fz - z0 as f32);
        let h = |cx: usize, cz: usize| self.heights[cz * self.cols + cx];
        let top = h(x0, z0) + (h(x1, z0) - h(x0, z0)) * tx;
        let bottom = h(x0, z1) + (h(x1, z1) - h(x0, z1)) * tx;
        top + (bottom - top) * tz
    }

    /// Water surface at (x, z): lake or sea level of the cell, river level, canal band;
    /// NAN on dry land.
    pub fn level(&self, x: f32, z: f32) -> f32 {
        if let Some(c) = self.cell_of(x, z)
            && let Some(lv) = self.levels.get(c)
            && !lv.is_nan()
        {
            return *lv;
        }
        for (i, r) in self.rivers.iter().enumerate() {
            let b = self.boxes[i];
            if x < b[0] || x > b[2] || z < b[1] || z > b[3] {
                continue;
            }
            if let Some(n) = bed::nearest(r, x, z)
                && n.d <= n.half
            {
                return n.level;
            }
        }
        if let Some(c) = self.canal
            && x >= c[0]
            && x <= c[2]
            && z >= c[1]
            && z <= c[3]
        {
            return SEA_LEVEL;
        }
        f32::NAN
    }

    pub fn is_water(&self, x: f32, z: f32) -> bool {
        !self.level(x, z).is_nan()
    }

    /// Fills `boxes` from `rivers` (after unpacking).
    pub fn index(&mut self) {
        self.boxes = self
            .rivers
            .iter()
            .map(|r| {
                let mut b = [f32::MAX, f32::MAX, f32::MIN, f32::MIN];
                let mut grow: f32 = 0.0;
                for p in r {
                    b = [b[0].min(p.x), b[1].min(p.z), b[2].max(p.x), b[3].max(p.z)];
                    grow = grow.max(p.width);
                }
                let g = grow * 1.5 + 8.0;
                [b[0] - g, b[1] - g, b[2] + g, b[3] + g]
            })
            .collect();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn river() -> Water {
        let p = |x: f32| RiverPoint {
            x,
            z: 0.0,
            width: 10.0,
            depth: 2.0,
            level: 1.0,
        };
        let mut w = Water {
            rivers: vec![vec![p(0.0), p(100.0)]],
            ..Default::default()
        };
        w.index();
        w
    }

    #[test]
    fn river_is_water_only_between_its_banks() {
        let w = river();
        assert_eq!(w.level(50.0, 3.0), 1.0);
        assert!(w.level(50.0, 8.0).is_nan());
    }

    #[test]
    fn lake_cells_and_canal_count_as_water() {
        let mut w = Water {
            ox: 0.0,
            oz: 0.0,
            cell: 10.0,
            cols: 2,
            rows: 2,
            levels: vec![f32::NAN, 5.0, f32::NAN, f32::NAN],
            canal: Some([100.0, 0.0, 120.0, 50.0]),
            ..Default::default()
        };
        w.index();
        assert_eq!(w.level(15.0, 5.0), 5.0);
        assert!(w.level(5.0, 5.0).is_nan());
        assert_eq!(w.level(110.0, 20.0), SEA_LEVEL);
    }
}
