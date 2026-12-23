//! Voxel grid around a building: which cells the shell touches and which lie inside of it.

use super::V;

/// Smallest cell edge (m); it is also the least distance of a core to the outside.
const CELL: f32 = 1.0;
/// Most cells along the longest side, larger buildings get larger cells.
const MOST: f32 = 96.0;

pub struct Grid {
    pub low: V,
    pub cell: f32,
    pub n: [usize; 3],
}

impl Grid {
    /// Grid around all corners with an empty cell on every side but the bottom.
    pub fn around(shells: &[Vec<V>]) -> Option<Grid> {
        let mut low = [f32::INFINITY; 3];
        let mut high = [f32::NEG_INFINITY; 3];
        for p in shells.iter().flatten() {
            for k in 0..3 {
                low[k] = low[k].min(p[k]);
                high[k] = high[k].max(p[k]);
            }
        }
        if low.iter().chain(&high).any(|v| !v.is_finite()) {
            return None;
        }
        let long = (0..3).map(|k| high[k] - low[k]).fold(0.0, f32::max);
        let cell = CELL.max(long / MOST);
        let mut n = [0; 3];
        for k in 0..3 {
            let below = if k == 1 { 0.0 } else { 1.5 };
            n[k] = ((high[k] - low[k]) / cell + below + 1.5).ceil() as usize;
            low[k] -= below * cell;
        }
        Some(Grid { low, cell, n })
    }

    pub fn len(&self) -> usize {
        self.n.iter().product()
    }

    pub fn at(&self, x: usize, y: usize, z: usize) -> usize {
        (y * self.n[2] + z) * self.n[0] + x
    }

    /// Low corner of cell x, y, z.
    pub fn corner(&self, c: [usize; 3]) -> V {
        [0, 1, 2].map(|k| self.low[k] + c[k] as f32 * self.cell)
    }

    /// True for every cell the outside does not reach and no triangle touches. The ground
    /// closes the shell from below.
    pub fn inside(&self, shell: &[V]) -> Vec<bool> {
        let mut free = vec![true; self.len()];
        let (tris, _) = shell.as_chunks::<3>();
        for t in tris {
            self.mark(t, &mut free);
        }
        let mut open = Vec::new();
        for y in 0..self.n[1] {
            for z in 0..self.n[2] {
                for x in 0..self.n[0] {
                    let edge = x == 0 || z == 0 || x + 1 == self.n[0] || z + 1 == self.n[2];
                    if edge || y + 1 == self.n[1] {
                        self.reach([x, y, z], &mut free, &mut open);
                    }
                }
            }
        }
        while let Some(c) = open.pop() {
            for k in 0..3 {
                for up in [false, true] {
                    let mut d = c;
                    d[k] = if up { c[k] + 1 } else { c[k].wrapping_sub(1) };
                    if d[k] < self.n[k] {
                        self.reach(d, &mut free, &mut open);
                    }
                }
            }
        }
        free
    }

    fn reach(&self, c: [usize; 3], free: &mut [bool], open: &mut Vec<[usize; 3]>) {
        let i = self.at(c[0], c[1], c[2]);
        if free[i] {
            free[i] = false;
            open.push(c);
        }
    }

    /// Clears all cells triangle `t` touches.
    fn mark(&self, t: &[V; 3], free: &mut [bool]) {
        let mut from = [0; 3];
        let mut to = [0; 3];
        for k in 0..3 {
            let lo = t[0][k].min(t[1][k]).min(t[2][k]) - self.low[k];
            let hi = t[0][k].max(t[1][k]).max(t[2][k]) - self.low[k];
            from[k] = ((lo / self.cell - 0.001).floor().max(0.0) as usize).min(self.n[k] - 1);
            to[k] = ((hi / self.cell + 0.001).floor().max(0.0) as usize).min(self.n[k] - 1);
        }
        for y in from[1]..=to[1] {
            for z in from[2]..=to[2] {
                for x in from[0]..=to[0] {
                    let i = self.at(x, y, z);
                    if free[i] {
                        let mid = self.corner([x, y, z]).map(|v| v + self.cell * 0.5);
                        free[i] = !touches(t, mid, self.cell * 0.501);
                    }
                }
            }
        }
    }
}

fn sub(a: V, b: V) -> V {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}

fn cross(a: V, b: V) -> V {
    [
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    ]
}

/// Separating axis test: triangle against the cube around `mid` with half edge `half`.
/// The bounding boxes are already known to overlap.
fn touches(t: &[V; 3], mid: V, half: f32) -> bool {
    let p = t.map(|v| sub(v, mid));
    let edges = [sub(p[1], p[0]), sub(p[2], p[1]), sub(p[0], p[2])];
    let apart = |axis: V| {
        let d = p.map(|v| v[0] * axis[0] + v[1] * axis[1] + v[2] * axis[2]);
        let r = half * (axis[0].abs() + axis[1].abs() + axis[2].abs());
        d.iter().all(|v| *v > r) || d.iter().all(|v| *v < -r)
    };
    if apart(cross(edges[0], edges[1])) {
        return false;
    }
    let units = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]];
    !edges
        .iter()
        .any(|e| units.iter().any(|u| apart(cross(*u, *e))))
}
