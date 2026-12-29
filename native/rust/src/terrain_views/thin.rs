//! Fewer triangles for the square grid mesh of a terrain tile: blocks of cells whose points lie
//! on their four triangles (height, color and normal within a tolerance) become one fan. All
//! points of the grid that a smaller neighbour uses stay in the fan, and all points on the edge
//! of the tile: no cracks, neither inside a tile nor between two tiles of different stages.

pub struct Tile<'a> {
    /// Points per side; the cells per side (one less) are a power of two.
    pub side: usize,
    /// Side of a cell (m).
    pub step: f32,
    pub height: &'a [f32],
    /// Color and alpha, normal of every point.
    pub look: &'a [[f32; 7]],
}

/// What a stage may change.
#[derive(Clone, Copy)]
pub struct Limits {
    /// The mesh may lie this far below and above the points (m).
    pub below: f32,
    pub above: f32,
    /// Difference of a color channel or of the normal.
    pub look: f32,
    /// Blocks up to this side (m) are too small at their distance for their look to matter.
    pub blind: f32,
}

impl Tile<'_> {
    fn fits(&self, x: usize, z: usize, size: usize, lim: &Limits) -> bool {
        let at = |i: usize, k: usize| (z + k) * self.side + x + i;
        let half = size / 2;
        let middle = at(half, half);
        let corners = [at(0, 0), at(size, 0), at(size, size), at(0, size)];
        let see = size as f32 * self.step > lim.blind;
        for k in 0..=size {
            for i in 0..=size {
                // Triangle of the fan: 0 north, 1 east, 2 south, 3 west.
                let (u, v) = (
                    i as f32 / size as f32 * 2.0 - 1.0,
                    k as f32 / size as f32 * 2.0 - 1.0,
                );
                let side = if v.abs() >= u.abs() {
                    if v < 0.0 { 0 } else { 2 }
                } else if u > 0.0 {
                    1
                } else {
                    3
                };
                let (out, along) = match side {
                    0 => (-v, u),
                    1 => (u, v),
                    2 => (v, -u),
                    _ => (-u, -v),
                };
                let (a, b) = (corners[side], corners[(side + 1) % 4]);
                let (wa, wb, wm) = ((out - along) * 0.5, (out + along) * 0.5, 1.0 - out);
                let p = at(i, k);
                let h = self.height[a] * wa + self.height[b] * wb + self.height[middle] * wm;
                let off = h - self.height[p];
                if off > lim.above || -off > lim.below {
                    return false;
                }
                if see {
                    for c in 0..7 {
                        let l = self.look[a][c] * wa + self.look[b][c] * wb;
                        let l = l + self.look[middle][c] * wm;
                        if (l - self.look[p][c]).abs() > lim.look {
                            return false;
                        }
                    }
                }
            }
        }
        true
    }

    /// Triangles of the stage with `lim`, three points each, seen from above.
    pub fn thin(&self, lim: &Limits) -> Vec<i32> {
        let n = self.side - 1;
        let mut leaves = Vec::new();
        self.split(0, 0, n, lim, &mut leaves);
        let mut used = vec![false; self.side * self.side];
        for i in 0..self.side {
            for p in [i, n * self.side + i, i * self.side, i * self.side + n] {
                used[p] = true;
            }
        }
        for &(x, z, size) in &leaves {
            for (i, k) in [(0, 0), (size, 0), (0, size), (size, size)] {
                used[(z + k) * self.side + x + i] = true;
            }
        }
        let mut out = Vec::with_capacity(leaves.len() * 9);
        for &(x, z, size) in &leaves {
            self.fan(x, z, size, &used, &mut out);
        }
        out
    }

    fn split(
        &self,
        x: usize,
        z: usize,
        size: usize,
        lim: &Limits,
        out: &mut Vec<(usize, usize, usize)>,
    ) {
        if size == 1 || self.fits(x, z, size, lim) {
            out.push((x, z, size));
            return;
        }
        let h = size / 2;
        for (i, k) in [(0, 0), (h, 0), (0, h), (h, h)] {
            self.split(x + i, z + k, h, lim, out);
        }
    }

    fn fan(&self, x: usize, z: usize, size: usize, used: &[bool], out: &mut Vec<i32>) {
        let at = |i: usize, k: usize| (z + k) * self.side + x + i;
        if size == 1 {
            let q = [at(0, 0), at(0, 1), at(1, 0), at(1, 0), at(0, 1), at(1, 1)];
            out.extend(q.map(|p| p as i32));
            return;
        }
        let middle = at(size / 2, size / 2) as i32;
        let mut ring = Vec::new();
        ring.extend((0..size).map(|i| at(0, i)));
        ring.extend((0..size).map(|i| at(i, size)));
        ring.extend((0..size).map(|i| at(size, size - i)));
        ring.extend((0..size).map(|i| at(size - i, 0)));
        ring.retain(|&p| used[p]);
        for (i, &p) in ring.iter().enumerate() {
            out.extend([middle, p as i32, ring[(i + 1) % ring.len()] as i32]);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;

    const EXACT: Limits = Limits {
        below: 0.01,
        above: 0.01,
        look: 0.01,
        blind: 0.0,
    };

    fn tile(side: usize, h: impl Fn(usize, usize) -> f32) -> (Vec<f32>, Vec<[f32; 7]>) {
        let height = (0..side * side).map(|p| h(p % side, p / side)).collect();
        (height, vec![[0.5; 7]; side * side])
    }

    /// Every point keeps its height within the limits, the whole square is covered once and
    /// every inner edge belongs to two triangles (no cracks), the edge of the tile is whole.
    fn check(t: &Tile, lim: &Limits) -> usize {
        let tris = t.thin(lim);
        let n = t.side - 1;
        let mut area = 0;
        let mut edges: HashMap<(i32, i32), i32> = HashMap::new();
        for tri in tris.chunks(3) {
            let p = |i: usize| {
                let v = tri[i] as usize;
                ((v % t.side) as i32, (v / t.side) as i32)
            };
            let (a, b, c) = (p(0), p(1), p(2));
            let twice = (b.1 - a.1) * (c.0 - a.0) - (b.0 - a.0) * (c.1 - a.1);
            assert!(twice > 0, "seen from above");
            area += twice;
            for (i, k) in [(0, 1), (1, 2), (2, 0)] {
                *edges.entry((tri[i], tri[k])).or_default() += 1;
            }
        }
        assert_eq!(area as usize, 2 * n * n);
        let mut open = 0;
        for (&(a, b), &count) in &edges {
            assert_eq!(count, 1);
            open += usize::from(!edges.contains_key(&(b, a)));
        }
        assert_eq!(open, 4 * n);
        tris.len() / 3
    }

    #[test]
    fn flat_ground_needs_only_its_edge() {
        let (height, look) = tile(33, |x, _| x as f32 * 0.5);
        let t = Tile {
            side: 33,
            step: 2.0,
            height: &height,
            look: &look,
        };
        assert_eq!(check(&t, &EXACT), 128);
    }

    #[test]
    fn a_step_stays_sharp_and_closed() {
        let (height, look) = tile(33, |x, z| if x > 13 && z > 6 { 3.0 } else { 0.0 });
        let t = Tile {
            side: 33,
            step: 2.0,
            height: &height,
            look: &look,
        };
        let count = check(&t, &EXACT);
        assert!(count < 800, "{count} of 2048");
        let tris = t.thin(&EXACT);
        for z in 0..33 {
            for p in [z * 33 + 13, z * 33 + 14] {
                assert!(z <= 7 || tris.contains(&p), "the step at {z}");
            }
        }
    }

    #[test]
    fn far_stages_use_less_and_never_rise_far() {
        let (height, look) = tile(65, |x, z| {
            (x as f32 * 0.3).sin() * 0.4 + (z as f32 * 0.21).cos() * 0.4
        });
        let t = Tile {
            side: 65,
            step: 2.0,
            height: &height,
            look: &look,
        };
        let near = check(&t, &EXACT);
        let far = check(
            &t,
            &Limits {
                below: 1.0,
                above: 0.12,
                look: 0.05,
                blind: 4.0,
            },
        );
        assert!(far * 2 < near, "{far} of {near}");
    }

    #[test]
    fn colors_keep_their_border() {
        let (height, mut look) = tile(33, |_, _| 0.0);
        for (p, l) in look.iter_mut().enumerate() {
            l[0] = if p % 33 > 10 { 1.0 } else { 0.0 };
        }
        let t = Tile {
            side: 33,
            step: 2.0,
            height: &height,
            look: &look,
        };
        assert!(check(&t, &EXACT) > 128);
        let blind = Limits {
            blind: 100.0,
            ..EXACT
        };
        assert_eq!(check(&t, &blind), 128);
    }
}
