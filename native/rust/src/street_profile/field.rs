//! Read access to the terrain height grid (counterpart of `HeightField.height_at`) and to
//! the water surfaces (counterpart of `HeightField.water_height_at`).

use crate::water::bed;
use crate::water::river::RiverPoint;

/// Clearance of a street over a water surface in m (street surface above the level):
/// leaves about 4 m below the bridge deck.
pub const WATER_CLEAR: f32 = 5.0;

/// Water surfaces: one level per grid cell (NaN = dry: sea, canal, lakes) and the rivers.
#[derive(Default)]
pub struct Water {
    pub cells: Vec<f32>,
    pub rivers: Vec<Vec<RiverPoint>>,
    /// Bounding box per river (x0, z0, x1, z1) including the banks.
    boxes: Vec<[f32; 4]>,
}

impl Water {
    pub fn new(cells: Vec<f32>, rivers: Vec<Vec<RiverPoint>>) -> Self {
        let boxes = rivers
            .iter()
            .map(|r| {
                let grow = r.iter().fold(0.0f32, |m, p| m.max(p.width)) + 2.0;
                let mut b = [
                    f32::INFINITY,
                    f32::INFINITY,
                    f32::NEG_INFINITY,
                    f32::NEG_INFINITY,
                ];
                for p in r {
                    b = [b[0].min(p.x), b[1].min(p.z), b[2].max(p.x), b[3].max(p.z)];
                }
                [b[0] - grow, b[1] - grow, b[2] + grow, b[3] + grow]
            })
            .collect();
        Water {
            cells,
            rivers,
            boxes,
        }
    }

    pub fn is_empty(&self) -> bool {
        self.rivers.is_empty() && self.cells.iter().all(|v| v.is_nan())
    }
}

/// Height grid: row by row, cell centers at `origin + (i + 0.5) * cell`.
pub struct Field<'a> {
    pub heights: &'a [f32],
    pub cols: usize,
    pub rows: usize,
    pub origin: [f32; 2],
    pub cell: f32,
    pub water: Option<&'a Water>,
}

impl Field<'_> {
    /// Bilinear between the cell centers, edge value outside; an empty grid is flat (0).
    pub fn height(&self, x: f32, z: f32) -> f32 {
        if self.cols == 0 || self.rows == 0 || self.heights.len() < self.cols * self.rows {
            return 0.0;
        }
        let fx = f64::from(x - self.origin[0]) / f64::from(self.cell) - 0.5;
        let fz = f64::from(z - self.origin[1]) / f64::from(self.cell) - 0.5;
        let ix = fx.floor();
        let iz = fz.floor();
        let tx = (fx - ix) as f32;
        let tz = (fz - iz) as f32;
        let (ix, iz) = (ix as i64, iz as i64);
        let a = lerp(self.at(ix, iz), self.at(ix + 1, iz), tx);
        let b = lerp(self.at(ix, iz + 1), self.at(ix + 1, iz + 1), tx);
        lerp(a, b, tz)
    }

    /// Street target height: terrain, never below the water line (0).
    pub fn target(&self, x: f32, z: f32) -> f32 {
        self.height(x, z).max(0.0)
    }

    /// Lowest street height at (x, z): [`WATER_CLEAR`] above a water surface, otherwise
    /// minus infinity.
    pub fn floor(&self, x: f32, z: f32) -> f32 {
        self.water_level(x, z)
            .map_or(f32::NEG_INFINITY, |l| l + WATER_CLEAR)
    }

    /// Water level at (x, z): cell level (sea, canal, lake) or a river covering the point.
    pub fn water_level(&self, x: f32, z: f32) -> Option<f32> {
        let w = self.water?;
        if !w.cells.is_empty() && w.cells.len() >= self.cols * self.rows && self.cols > 0 {
            let cx = ((x - self.origin[0]) / self.cell).floor() as i64;
            let cz = ((z - self.origin[1]) / self.cell).floor() as i64;
            if cx >= 0 && cz >= 0 && (cx as usize) < self.cols && (cz as usize) < self.rows {
                let v = w.cells[cz as usize * self.cols + cx as usize];
                if !v.is_nan() {
                    return Some(v);
                }
            }
        }
        for (r, b) in w.rivers.iter().zip(&w.boxes) {
            if x < b[0] || z < b[1] || x > b[2] || z > b[3] {
                continue;
            }
            if let Some(n) = bed::nearest(r, x, z)
                && n.d <= n.half
            {
                return Some(n.level);
            }
        }
        None
    }

    fn at(&self, ix: i64, iz: i64) -> f32 {
        let cx = ix.clamp(0, self.cols as i64 - 1) as usize;
        let cz = iz.clamp(0, self.rows as i64 - 1) as usize;
        self.heights[cz * self.cols + cx]
    }
}

fn lerp(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bilinear_between_centers() {
        let h = [0.0, 10.0, 0.0, 10.0];
        let f = Field {
            heights: &h,
            cols: 2,
            rows: 2,
            origin: [0.0, 0.0],
            cell: 8.0,
            water: None,
        };
        assert!((f.height(4.0, 4.0) - 0.0).abs() < 1e-5);
        assert!((f.height(8.0, 4.0) - 5.0).abs() < 1e-5);
        assert!((f.height(100.0, 4.0) - 10.0).abs() < 1e-5);
    }

    #[test]
    fn empty_is_flat() {
        let f = Field {
            heights: &[],
            cols: 0,
            rows: 0,
            origin: [0.0, 0.0],
            cell: 8.0,
            water: None,
        };
        assert_eq!(f.height(3.0, 3.0), 0.0);
    }
}
