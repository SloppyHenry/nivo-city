//! Read access to the terrain height grid (counterpart of `HeightField.height_at`).

/// Height grid: row by row, cell centers at `origin + (i + 0.5) * cell`.
pub struct Field<'a> {
    pub heights: &'a [f32],
    pub cols: usize,
    pub rows: usize,
    pub origin: [f32; 2],
    pub cell: f32,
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
        };
        assert_eq!(f.height(3.0, 3.0), 0.0);
    }
}
