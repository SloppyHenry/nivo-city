//! Depth pictures of a building model: the model seen from its four sides, one cell per 25 cm.
//! Every cell knows how far out the outermost surface lies and whether it glows.

/// Edge length of a cell in m.
pub const CELL: f32 = 0.25;
/// Largest picture (cells along one axis); larger models are cut.
const MOST: usize = 1200;
/// Emission strength (energy) from which a surface counts as window and as neon.
const WINDOW: f32 = 0.1;
const NEON: f32 = 1.5;
/// Triangles reach this much (share of the triangle) over their edge, so no seam stays open.
const SEAM: f32 = 0.02;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Side {
    Front = 0,
    Back = 1,
    Left = 2,
    Right = 3,
}

pub const SIDES: [Side; 4] = [Side::Front, Side::Back, Side::Left, Side::Right];

impl Side {
    /// Along the wall, height, outward.
    pub fn flat(self, p: [f32; 3]) -> [f32; 3] {
        match self {
            Side::Front => [p[0], p[1], -p[2]],
            Side::Back => [p[0], p[1], p[2]],
            Side::Left => [p[2], p[1], -p[0]],
            Side::Right => [p[2], p[1], p[0]],
        }
    }

    /// Back from [`Side::flat`].
    pub fn solid(self, q: [f32; 3]) -> [f32; 3] {
        match self {
            Side::Front => [q[0], q[1], -q[2]],
            Side::Back => [q[0], q[1], q[2]],
            Side::Left => [-q[2], q[1], q[0]],
            Side::Right => [q[2], q[1], q[0]],
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Glow {
    None,
    Window,
    Neon,
}

/// A triangle with its emission strength.
pub struct Tri {
    pub p: [[f32; 3]; 3],
    pub energy: f32,
}

pub struct Picture {
    pub side: Side,
    pub nu: usize,
    pub ny: usize,
    u0: f32,
    y0: f32,
    depth: Vec<f32>,
    glow: Vec<Glow>,
}

impl Picture {
    pub fn of(side: Side, tris: &[Tri]) -> Option<Self> {
        let mut lo = [f32::MAX; 2];
        let mut hi = [f32::MIN; 2];
        for q in tris.iter().flat_map(|t| t.p.map(|p| side.flat(p))) {
            for k in 0..2 {
                lo[k] = lo[k].min(q[k]);
                hi[k] = hi[k].max(q[k]);
            }
        }
        lo[1] = lo[1].max(0.0);
        if tris.is_empty() || hi[0] - lo[0] < CELL || hi[1] - lo[1] < CELL {
            return None;
        }
        let cells = |k: usize| (((hi[k] - lo[k]) / CELL).ceil() as usize).clamp(1, MOST);
        let (nu, ny) = (cells(0), cells(1));
        let mut out = Self {
            side,
            nu,
            ny,
            u0: lo[0],
            y0: lo[1],
            depth: vec![f32::NEG_INFINITY; nu * ny],
            glow: vec![Glow::None; nu * ny],
        };
        for t in tris {
            out.draw(t);
        }
        Some(out)
    }

    fn draw(&mut self, t: &Tri) {
        let q = t.p.map(|p| self.side.flat(p));
        let cross = |a: [f32; 3], b: [f32; 3], u: f32, y: f32| {
            (b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (u - a[0])
        };
        let area = cross(q[0], q[1], q[2][0], q[2][1]);
        if area.abs() < 1e-5 {
            return;
        }
        let glow = match t.energy {
            e if e >= NEON => Glow::Neon,
            e if e >= WINDOW => Glow::Window,
            _ => Glow::None,
        };
        let span = |k: usize, from: f32, most: usize| {
            let lo = q[0][k].min(q[1][k]).min(q[2][k]);
            let hi = q[0][k].max(q[1][k]).max(q[2][k]);
            let a = ((lo - from) / CELL - 0.5).ceil().max(0.0) as usize;
            let b = ((hi - from) / CELL - 0.5).floor();
            (b >= 0.0).then(|| (a, (b as usize).min(most - 1)))
        };
        let (Some((u_lo, u_hi)), Some((y_lo, y_hi))) =
            (span(0, self.u0, self.nu), span(1, self.y0, self.ny))
        else {
            return;
        };
        for j in y_lo..=y_hi {
            for i in u_lo..=u_hi {
                let (u, y) = (self.u(i), self.y(j));
                let w = [
                    cross(q[1], q[2], u, y) / area,
                    cross(q[2], q[0], u, y) / area,
                    cross(q[0], q[1], u, y) / area,
                ];
                if w.iter().any(|x| *x < -SEAM) {
                    continue;
                }
                let d = w[0] * q[0][2] + w[1] * q[1][2] + w[2] * q[2][2];
                let at = j * self.nu + i;
                if d > self.depth[at] {
                    self.depth[at] = d;
                    self.glow[at] = glow;
                }
            }
        }
    }

    /// Middle of column `i` along the wall.
    pub fn u(&self, i: usize) -> f32 {
        self.u0 + (i as f32 + 0.5) * CELL
    }

    /// Middle of row `j` above the ground.
    pub fn y(&self, j: usize) -> f32 {
        self.y0 + (j as f32 + 0.5) * CELL
    }

    /// Column whose middle lies at `u`.
    pub fn column(&self, u: f32) -> usize {
        ((u - self.u0) / CELL - 0.5).round().max(0.0) as usize
    }

    /// Row that contains height `y`.
    pub fn row(&self, y: f32) -> usize {
        ((y - self.y0) / CELL).max(0.0) as usize
    }

    /// Outward distance of the surface, None where there is none.
    pub fn depth(&self, i: usize, j: usize) -> Option<f32> {
        if i >= self.nu || j >= self.ny {
            return None;
        }
        let d = self.depth[j * self.nu + i];
        d.is_finite().then_some(d)
    }

    pub fn glow(&self, i: usize, j: usize) -> Glow {
        self.glow[j * self.nu + i]
    }

    /// Area in m² that glows as neon.
    pub fn neon_m2(&self) -> f32 {
        self.glow.iter().filter(|g| **g == Glow::Neon).count() as f32 * CELL * CELL
    }
}
