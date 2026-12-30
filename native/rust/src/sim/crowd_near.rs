//! Sidewalk nodes by place: finds the nearest one without looking at every node of the city.
//! Same answers as looking at all of them (of equally near ones the first counts).

use std::collections::HashMap;

/// Edge (m) of a cell.
const CELL: f32 = 16.0;

pub struct NodeGrid<'a> {
    nodes: &'a [[f32; 2]],
    cells: HashMap<(i32, i32), Vec<u32>>,
    /// Lowest and highest cell with nodes.
    lo: (i32, i32),
    hi: (i32, i32),
}

fn cell(p: [f32; 2]) -> (i32, i32) {
    ((p[0] / CELL).floor() as i32, (p[1] / CELL).floor() as i32)
}

fn dist2(a: [f32; 2], b: [f32; 2]) -> f32 {
    (a[0] - b[0]).powi(2) + (a[1] - b[1]).powi(2)
}

impl<'a> NodeGrid<'a> {
    pub fn new(nodes: &'a [[f32; 2]]) -> Self {
        let mut cells: HashMap<(i32, i32), Vec<u32>> = HashMap::new();
        let (mut lo, mut hi) = ((i32::MAX, i32::MAX), (i32::MIN, i32::MIN));
        for (k, &p) in nodes.iter().enumerate() {
            let c = cell(p);
            lo = (lo.0.min(c.0), lo.1.min(c.1));
            hi = (hi.0.max(c.0), hi.1.max(c.1));
            cells.entry(c).or_default().push(k as u32);
        }
        Self {
            nodes,
            cells,
            lo,
            hi,
        }
    }

    /// The node nearest to `p`.
    pub fn nearest(&self, p: [f32; 2]) -> Option<usize> {
        if self.nodes.is_empty() {
            return None;
        }
        let c = cell(p);
        let far = [
            self.lo.0 - c.0,
            c.0 - self.hi.0,
            self.lo.1 - c.1,
            c.1 - self.hi.1,
        ];
        let first = far.into_iter().max().unwrap_or(0).max(0);
        let last = [
            c.0 - self.lo.0,
            self.hi.0 - c.0,
            c.1 - self.lo.1,
            self.hi.1 - c.1,
        ];
        let last = last.into_iter().max().unwrap_or(0);
        let mut best: Option<(f32, usize)> = None;
        for ring in first..=last {
            // Whatever lies in this ring is at least this far away.
            let least = (ring - 1).max(0) as f32 * CELL;
            if best.is_some_and(|b| b.0 < least * least) {
                break;
            }
            self.each_in_ring(c, ring, |k| {
                let d = dist2(self.nodes[k], p);
                if best.is_none_or(|b| d < b.0 || (d == b.0 && k < b.1)) {
                    best = Some((d, k));
                }
            });
        }
        best.map(|b| b.1)
    }

    fn each_in_ring(&self, c: (i32, i32), ring: i32, mut f: impl FnMut(usize)) {
        let mut look = |x: i32, z: i32| {
            for &k in self.cells.get(&(x, z)).into_iter().flatten() {
                f(k as usize);
            }
        };
        for x in (c.0 - ring).max(self.lo.0)..=(c.0 + ring).min(self.hi.0) {
            if (x - c.0).abs() == ring {
                for z in (c.1 - ring).max(self.lo.1)..=(c.1 + ring).min(self.hi.1) {
                    look(x, z);
                }
            } else {
                look(x, c.1 - ring);
                look(x, c.1 + ring);
            }
        }
    }

    /// All nodes within `r` (m) of `p` and some around them, in their order.
    pub fn around(&self, p: [f32; 2], r: f32) -> Vec<usize> {
        let (lo, hi) = (cell([p[0] - r, p[1] - r]), cell([p[0] + r, p[1] + r]));
        let mut out: Vec<usize> = (lo.0..=hi.0)
            .flat_map(|x| (lo.1..=hi.1).map(move |z| (x, z)))
            .filter_map(|c| self.cells.get(&c))
            .flatten()
            .map(|&k| k as usize)
            .collect();
        out.sort_unstable();
        out
    }
}

#[cfg(test)]
mod tests {
    use super::super::rng::GodotRng;
    use super::*;

    #[test]
    fn same_as_looking_at_all() {
        let mut rng = GodotRng::new(7);
        let mut spot = |size: f64| [(rng.randf() * size) as f32, (rng.randf() * size) as f32];
        // Two villages far apart, so that rings without any node lie between.
        let mut nodes: Vec<[f32; 2]> = (0..300).map(|_| spot(200.0)).collect();
        nodes.extend((0..50).map(|_| spot(40.0)).map(|p| [p[0] + 900.0, p[1]]));
        nodes.push(nodes[3]);
        let grid = NodeGrid::new(&nodes);
        for _ in 0..500 {
            let q = spot(1400.0);
            let p = [q[0] - 200.0, q[1] * 0.3 - 100.0];
            let all =
                (0..nodes.len()).min_by(|&a, &b| dist2(nodes[a], p).total_cmp(&dist2(nodes[b], p)));
            assert_eq!(grid.nearest(p), all, "{p:?}");
            let near: Vec<usize> = (grid.around(p, 25.0).into_iter())
                .filter(|&k| dist2(nodes[k], p) < 625.0)
                .collect();
            let want: Vec<usize> = (0..nodes.len())
                .filter(|&k| dist2(nodes[k], p) < 625.0)
                .collect();
            assert_eq!(near, want);
        }
        assert_eq!(NodeGrid::new(&[]).nearest([0.0, 0.0]), None);
    }
}
