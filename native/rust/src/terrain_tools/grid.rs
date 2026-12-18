//! Shared grid geometry of the terrain kernels: cell centers, clipped boxes, locks, falloff.

/// Height grid frame: size, origin, cell edge and height limits (all in m).
#[derive(Clone, Copy, Debug)]
pub struct Field {
    pub cols: i32,
    pub rows: i32,
    pub ox: f32,
    pub oz: f32,
    pub cell: f32,
    pub lo: f32,
    pub hi: f32,
}

/// Cell range `[x0, x1) x [z0, z1)`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct CellBox {
    pub x0: i32,
    pub x1: i32,
    pub z0: i32,
    pub z1: i32,
}

impl CellBox {
    pub fn is_empty(&self) -> bool {
        self.x0 >= self.x1 || self.z0 >= self.z1
    }
}

impl Field {
    pub fn len(&self) -> usize {
        (self.cols.max(0) as usize) * (self.rows.max(0) as usize)
    }

    /// True if the frame is usable for `heights` of length `n`.
    pub fn fits(&self, n: usize) -> bool {
        self.cols > 1 && self.rows > 1 && self.cell > 0.0 && n >= self.len()
    }

    pub fn idx(&self, ix: i32, iz: i32) -> usize {
        (iz as usize) * (self.cols as usize) + (ix as usize)
    }

    /// World position (x, z) of the center of cell (ix, iz).
    pub fn center(&self, ix: i32, iz: i32) -> (f32, f32) {
        (
            self.ox + (ix as f32 + 0.5) * self.cell,
            self.oz + (iz as f32 + 0.5) * self.cell,
        )
    }

    /// Clipped cell box covering the world rectangle `[x0, x1] x [z0, z1]`.
    pub fn box_of(&self, x0: f32, z0: f32, x1: f32, z1: f32) -> CellBox {
        let c = |v: f32, o: f32| ((v - o) / self.cell).floor() as i32;
        CellBox {
            x0: (c(x0, self.ox) - 1).max(0),
            x1: (c(x1, self.ox) + 2).min(self.cols),
            z0: (c(z0, self.oz) - 1).max(0),
            z1: (c(z1, self.oz) + 2).min(self.rows),
        }
    }

    /// Clipped cell box around the circle at `p` with `radius`.
    pub fn box_around(&self, p: (f32, f32), radius: f32) -> CellBox {
        self.box_of(p.0 - radius, p.1 - radius, p.0 + radius, p.1 + radius)
    }

    pub fn clamp(&self, v: f32) -> f32 {
        v.clamp(self.lo, self.hi)
    }

    /// Height at world (x, z): bilinear between the cell centers (edge value outside).
    pub fn height_at(&self, h: &[f32], x: f32, z: f32) -> f32 {
        let u = (x - self.ox) / self.cell - 0.5;
        let v = (z - self.oz) / self.cell - 0.5;
        bilinear(self, h, u, v).0
    }
}

/// Height and gradient (per cell) at center space (u, v): cell centers lie on integers.
pub fn bilinear(f: &Field, h: &[f32], u: f32, v: f32) -> (f32, f32, f32) {
    let ix = (u.floor() as i32).clamp(0, f.cols - 2);
    let iz = (v.floor() as i32).clamp(0, f.rows - 2);
    let fx = (u - ix as f32).clamp(0.0, 1.0);
    let fz = (v - iz as f32).clamp(0.0, 1.0);
    let h00 = h[f.idx(ix, iz)];
    let h10 = h[f.idx(ix + 1, iz)];
    let h01 = h[f.idx(ix, iz + 1)];
    let h11 = h[f.idx(ix + 1, iz + 1)];
    let gx = (h10 - h00) * (1.0 - fz) + (h11 - h01) * fz;
    let gz = (h01 - h00) * (1.0 - fx) + (h11 - h10) * fx;
    let top = h00 + (h10 - h00) * fx;
    let bottom = h01 + (h11 - h01) * fx;
    (top + (bottom - top) * fz, gx, gz)
}

/// False if cell `i` lies under a road (`locked[i] == 1`).
pub fn free(locked: &[u8], i: usize) -> bool {
    i >= locked.len() || locked[i] != 1
}

pub fn smoothstep(edge0: f32, edge1: f32, x: f32) -> f32 {
    if edge1 <= edge0 {
        return if x < edge0 { 0.0 } else { 1.0 };
    }
    let t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// Brush weight at distance `d`: 1 inside `core * radius`, soft to 0 at `radius`.
pub fn falloff(d: f32, radius: f32, core: f32) -> f32 {
    if d > radius {
        return 0.0;
    }
    1.0 - smoothstep(core * radius, radius, d)
}

pub fn lerp(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

pub fn dist(a: (f32, f32), b: (f32, f32)) -> f32 {
    ((a.0 - b.0).powi(2) + (a.1 - b.1).powi(2)).sqrt()
}
