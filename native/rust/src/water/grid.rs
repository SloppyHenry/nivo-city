//! Read-only view of the terrain height grid (`HeightField` in GDScript).

/// Height grid: `cols * rows` cell values, row by row, origin = top left corner.
#[derive(Clone, Copy)]
pub struct Grid<'a> {
    pub heights: &'a [f32],
    pub cols: i32,
    pub rows: i32,
    pub ox: f32,
    pub oz: f32,
    pub cell: f32,
}

impl Grid<'_> {
    /// Value of cell (ix, iz), clamped to the grid edge.
    pub fn at(&self, ix: i32, iz: i32) -> f32 {
        let x = ix.clamp(0, self.cols - 1);
        let z = iz.clamp(0, self.rows - 1);
        self.heights[(z * self.cols + x) as usize]
    }

    /// Bilinear height between the cell centers (same as `HeightField.height_at`).
    pub fn height_at(&self, x: f32, z: f32) -> f32 {
        let fx = (x - self.ox) / self.cell - 0.5;
        let fz = (z - self.oz) / self.cell - 0.5;
        let ix = fx.floor() as i32;
        let iz = fz.floor() as i32;
        let tx = fx - ix as f32;
        let tz = fz - iz as f32;
        let a = lerp(self.at(ix, iz), self.at(ix + 1, iz), tx);
        let b = lerp(self.at(ix, iz + 1), self.at(ix + 1, iz + 1), tx);
        lerp(a, b, tz)
    }

    /// Cell that contains (x, z), not clamped.
    pub fn cell_of(&self, x: f32, z: f32) -> (i32, i32) {
        (
            ((x - self.ox) / self.cell).floor() as i32,
            ((z - self.oz) / self.cell).floor() as i32,
        )
    }

    pub fn valid(&self) -> bool {
        self.cols >= 2
            && self.rows >= 2
            && self.cell > 0.0
            && self.heights.len() == (self.cols * self.rows) as usize
    }
}

pub fn lerp(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

pub fn smoothstep(t: f32) -> f32 {
    let t = t.clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

#[cfg(test)]
pub fn slope_grid(cols: i32, rows: i32, f: impl Fn(f32, f32) -> f32) -> Vec<f32> {
    let mut out = Vec::with_capacity((cols * rows) as usize);
    for iz in 0..rows {
        for ix in 0..cols {
            out.push(f(ix as f32 * 8.0 + 4.0, iz as f32 * 8.0 + 4.0));
        }
    }
    out
}
