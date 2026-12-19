//! Read-only height grid of the views: cell (ix, iz) at index `iz * cols + ix`,
//! heights in m, cell edge `cell` in m.

#[derive(Clone, Copy)]
pub struct Grid<'a> {
    pub h: &'a [f32],
    pub cols: i32,
    pub rows: i32,
    pub cell: f32,
}

/// Cell range `[x0, x1) x [z0, z1)`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Rect {
    pub x0: i32,
    pub z0: i32,
    pub x1: i32,
    pub z1: i32,
}

impl Rect {
    pub fn w(&self) -> i32 {
        (self.x1 - self.x0).max(0)
    }

    pub fn h(&self) -> i32 {
        (self.z1 - self.z0).max(0)
    }
}

impl Grid<'_> {
    pub fn valid(&self) -> bool {
        self.cols > 0 && self.rows > 0 && self.cell > 0.0 && self.h.len() >= self.len()
    }

    pub fn len(&self) -> usize {
        (self.cols.max(0) as usize) * (self.rows.max(0) as usize)
    }

    pub fn idx(&self, ix: i32, iz: i32) -> usize {
        (iz as usize) * (self.cols as usize) + (ix as usize)
    }

    /// Height of cell (ix, iz), clamped to the grid.
    pub fn at(&self, ix: i32, iz: i32) -> f32 {
        let x = ix.clamp(0, self.cols - 1);
        let z = iz.clamp(0, self.rows - 1);
        self.h[self.idx(x, z)]
    }

    /// `r` clipped to the grid.
    pub fn clip(&self, r: Rect) -> Rect {
        Rect {
            x0: r.x0.clamp(0, self.cols),
            z0: r.z0.clamp(0, self.rows),
            x1: r.x1.clamp(0, self.cols),
            z1: r.z1.clamp(0, self.rows),
        }
    }
}

/// Smallest cell rect holding every cell where `a` and `b` differ; None if equal.
pub fn diff_rect(a: &[f32], b: &[f32], cols: i32) -> Option<Rect> {
    if cols <= 0 || a.len() != b.len() {
        return None;
    }
    let mut r: Option<Rect> = None;
    for (i, (x, y)) in a.iter().zip(b).enumerate() {
        if x.to_bits() == y.to_bits() {
            continue;
        }
        let (ix, iz) = ((i as i32) % cols, (i as i32) / cols);
        r = Some(match r {
            None => Rect {
                x0: ix,
                z0: iz,
                x1: ix + 1,
                z1: iz + 1,
            },
            Some(o) => Rect {
                x0: o.x0.min(ix),
                z0: o.z0.min(iz),
                x1: o.x1.max(ix + 1),
                z1: o.z1.max(iz + 1),
            },
        });
    }
    r
}
