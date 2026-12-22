//! Nobody gets locked in: free places for a figure that appears somewhere (start, save, out of
//! a car or taxi), and whether one can walk away from a place.

use super::grid::{Figure, Solid, Solids, V2, along, dot, sub};

/// A place counts as open if one can get this far away from it (m), looked up in steps (m).
const OPEN: f32 = 4.0;
const GRID: f32 = 0.25;
/// Rings searched around a blocked place: width (m), count, directions.
const RING: f32 = 0.4;
const RINGS: usize = 75;
const TURNS: usize = 16;

impl Solids {
    /// A figure fits at `p`.
    pub fn free(&self, p: V2, y: f32, f: Figure, cars: &[Solid]) -> bool {
        self.deepest(p, y, f, cars).is_none_or(|t| t.depth <= 0.02) && !self.walls.inside(p)
    }

    /// One can walk from `p` at least [`OPEN`] m away.
    pub fn open(&self, p: V2, y: f32, f: Figure, cars: &[Solid]) -> bool {
        let n = (OPEN / GRID) as i32;
        let w = (2 * n + 1) as usize;
        let mut seen = vec![false; w * w];
        let mut todo = vec![(0i32, 0i32)];
        while let Some((i, j)) = todo.pop() {
            if i * i + j * j >= n * n {
                return true;
            }
            for (a, b) in [(i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)] {
                let k = (b + n) as usize * w + (a + n) as usize;
                let q = [p[0] + a as f32 * GRID, p[1] + b as f32 * GRID];
                if !seen[k] {
                    seen[k] = true;
                    // Walls are found near their edge, so nobody gets into a building here.
                    if self.deepest(q, y, f, cars).is_none_or(|t| t.depth <= 0.02) {
                        todo.push((a, b));
                    }
                }
            }
        }
        false
    }

    /// `p` itself if a figure can stand there and walk away, else the nearest such place.
    pub fn free_spot(&self, p: V2, y: f32, f: Figure, cars: &[Solid]) -> V2 {
        let good = |q: V2| self.free(q, y, f, cars) && self.open(q, y, f, cars);
        if good(p) {
            return p;
        }
        for ring in 1..=RINGS {
            let r = ring as f32 * RING;
            for k in 0..TURNS {
                let a = k as f32 / TURNS as f32 * std::f32::consts::TAU;
                let q = [p[0] + a.sin() * r, p[1] + a.cos() * r];
                if good(q) {
                    return q;
                }
            }
        }
        p
    }

    /// Nothing solid between `a` and `b`.
    fn clear(&self, a: V2, b: V2, y: f32, cars: &[Solid]) -> bool {
        let thin = Figure {
            wall: 0.05,
            thing: 0.05,
        };
        let d = sub(b, a);
        let n = (dot(d, d).sqrt() / 0.1).ceil().max(1.0);
        (0..=n as usize).all(|i| self.free(along(a, d, i as f32 / n), y, thin, cars))
    }

    /// Where somebody gets out of a car at `at` (half size `half`): beside the driver's door,
    /// else the other side, front or back, never through a wall or another car. `cars`
    /// without the own one; `side` is the usual distance from the car's middle.
    #[allow(clippy::too_many_arguments)]
    pub fn exit(
        &self,
        at: V2,
        yaw: f32,
        half: V2,
        side: f32,
        y: f32,
        f: Figure,
        cars: &[Solid],
    ) -> V2 {
        let (s, c) = yaw.sin_cos();
        let near = half[0] + f.thing + 0.1;
        let far = side.max(near);
        let mut tries: Vec<V2> = Vec::new();
        for k in [1.0, -1.0] {
            for dz in [0.0, half[1] * 0.6, -half[1] * 0.6] {
                for d in [far, (far + near) * 0.5, near] {
                    tries.push([k * d, dz]);
                }
            }
        }
        let end = half[1] + f.thing + 0.2;
        tries.extend([[0.0, -end], [0.0, end]]);
        let own = Solid {
            half,
            ..Solid::car(at, yaw)
        };
        let mut all = cars.to_vec();
        all.push(own);
        for l in tries {
            let q = [at[0] + c * l[0] + s * l[1], at[1] - s * l[0] + c * l[1]];
            // From the car's edge outwards.
            let edge = [l[0].clamp(-half[0], half[0]), l[1].clamp(-half[1], half[1])];
            let e = [
                at[0] + c * edge[0] + s * edge[1],
                at[1] - s * edge[0] + c * edge[1],
            ];
            if self.free(q, y, f, &all) && self.clear(e, q, y, cars) && self.open(q, y, f, &all) {
                return q;
            }
        }
        self.free_spot([at[0] + c * far, at[1] - s * far], y, f, &all)
    }
}
