//! What is a step in front of a door: the level faces of the house model there, read on a fine
//! grid (the highest face over each cell) and joined into rectangles.

/// How far into the house, out to the street and to the sides of the door a step may reach (m).
const INWARD: f32 = 0.35;
const OUTWARD: f32 = 1.5;
const SIDE: f32 = 0.8;
/// Height of a step above the foot of the house (m).
const LOW: f32 = 0.03;
const HIGH: f32 = 0.65;
/// Steeper faces are no floor.
const LEVEL: f32 = 0.9;
/// Edge of a grid cell (m).
const CELL: f32 = 0.05;

/// `[x0, z0, x1, z1, y]` of the treads near the door at `pos` (xz) facing `dir`.
pub fn step_rects(faces: &[[f32; 3]], pos: [f32; 2], dir: [f32; 2], width: f32) -> Vec<[f32; 5]> {
    let grid = Grid::around(pos, dir, width / 2.0 + SIDE);
    let mut heights = vec![0i32; grid.wide * grid.deep];
    for t in faces.as_chunks::<3>().0 {
        let y = t[0][1].max(t[1][1]).max(t[2][1]);
        if (LOW..=HIGH).contains(&y) && level(t[0], t[1], t[2]) {
            grid.raise(&mut heights, t, (y * 100.0).round() as i32);
        }
    }
    grid.flatten_ridges(&mut heights);
    grid.rects(&heights)
}

/// The cells around one door, in model xz.
struct Grid {
    x0: f32,
    z0: f32,
    wide: usize,
    deep: usize,
}

impl Grid {
    fn around(pos: [f32; 2], dir: [f32; 2], side: f32) -> Self {
        let (mut lo, mut hi) = (pos, pos);
        for (out, aside) in [
            (-INWARD, side),
            (-INWARD, -side),
            (OUTWARD, side),
            (OUTWARD, -side),
        ] {
            let p = [
                pos[0] + dir[0] * out - dir[1] * aside,
                pos[1] + dir[1] * out + dir[0] * aside,
            ];
            for i in 0..2 {
                lo[i] = lo[i].min(p[i]);
                hi[i] = hi[i].max(p[i]);
            }
        }
        Self {
            x0: lo[0],
            z0: lo[1],
            wide: ((hi[0] - lo[0]) / CELL).round() as usize,
            deep: ((hi[1] - lo[1]) / CELL).round() as usize,
        }
    }

    /// Raises the cells whose centre the triangle covers to `height` (cm).
    fn raise(&self, heights: &mut [i32], t: &[[f32; 3]; 3], height: i32) {
        let xs = [t[0][0], t[1][0], t[2][0]];
        let zs = [t[0][2], t[1][2], t[2][2]];
        let cells = |v: [f32; 3], from: f32, count: usize| {
            let lo = v.into_iter().fold(f32::MAX, f32::min);
            let hi = v.into_iter().fold(f32::MIN, f32::max);
            let first = ((lo - from) / CELL).floor().max(0.0) as usize;
            let end = ((hi - from) / CELL).ceil().max(0.0) as usize;
            first.min(count)..end.min(count)
        };
        for k in cells(zs, self.z0, self.deep) {
            for j in cells(xs, self.x0, self.wide) {
                let x = self.x0 + (j as f32 + 0.5) * CELL;
                let z = self.z0 + (k as f32 + 0.5) * CELL;
                let side = |a: usize, b: usize| {
                    (xs[b] - xs[a]) * (z - zs[a]) - (zs[b] - zs[a]) * (x - xs[a])
                };
                let s = [side(0, 1), side(1, 2), side(2, 0)];
                if s.iter().all(|&v| v >= -1e-6) || s.iter().all(|&v| v <= 1e-6) {
                    let cell = &mut heights[k * self.wide + j];
                    *cell = (*cell).max(height);
                }
            }
        }
    }

    /// A rail or a post a single cell wide is nothing to stand on: it takes the height beside it.
    fn flatten_ridges(&self, heights: &mut [i32]) {
        for (step, along, across) in [(1, self.wide, self.deep), (self.wide, self.deep, self.wide)]
        {
            let line = if step == 1 { self.wide } else { 1 };
            for k in 0..across {
                for j in 1..along.saturating_sub(1) {
                    let at = k * line + j * step;
                    let beside = heights[at - step].max(heights[at + step]);
                    heights[at] = heights[at].min(beside);
                }
            }
        }
    }

    /// Runs of one height along x, joined with the same run in the row before.
    fn rects(&self, heights: &[i32]) -> Vec<[f32; 5]> {
        // (first cell, end cell, height) -> first row, for the runs still growing.
        let mut open: Vec<((usize, usize, i32), usize)> = Vec::new();
        let mut out = Vec::new();
        for k in 0..=self.deep {
            let mut runs = Vec::new();
            let mut j = 0;
            while k < self.deep && j < self.wide {
                let h = heights[k * self.wide + j];
                let start = j;
                while j < self.wide && heights[k * self.wide + j] == h {
                    j += 1;
                }
                if h > 0 {
                    runs.push((start, j, h));
                }
            }
            open.retain(|&(run, first)| {
                let grows = runs.contains(&run);
                if !grows {
                    out.push(self.rect(run, first, k));
                }
                grows
            });
            for run in runs {
                if !open.iter().any(|o| o.0 == run) {
                    open.push((run, k));
                }
            }
        }
        out
    }

    fn rect(&self, (from, to, h): (usize, usize, i32), first: usize, end: usize) -> [f32; 5] {
        [
            self.x0 + from as f32 * CELL,
            self.z0 + first as f32 * CELL,
            self.x0 + to as f32 * CELL,
            self.z0 + end as f32 * CELL,
            h as f32 / 100.0,
        ]
    }
}

/// Whether the triangle lies flat enough to stand on (either winding).
fn level(a: [f32; 3], b: [f32; 3], c: [f32; 3]) -> bool {
    let u = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
    let v = [c[0] - a[0], c[1] - a[1], c[2] - a[2]];
    let n = [
        u[1] * v[2] - u[2] * v[1],
        u[2] * v[0] - u[0] * v[2],
        u[0] * v[1] - u[1] * v[0],
    ];
    let len = (n[0] * n[0] + n[1] * n[1] + n[2] * n[2]).sqrt();
    len > 1e-6 && n[1].abs() / len >= LEVEL
}

#[cfg(test)]
mod tests {
    use super::step_rects;

    fn quad(x0: f32, z0: f32, x1: f32, z1: f32, y: f32) -> [[f32; 3]; 6] {
        let (a, b) = ([x0, y, z0], [x1, y, z0]);
        let (c, d) = ([x1, y, z1], [x0, y, z1]);
        [a, b, c, a, c, d]
    }

    #[test]
    fn the_step_before_the_door_is_found_as_one() {
        let mut faces = quad(-2.8, -4.9, -1.2, -4.4, 0.25).to_vec();
        faces.extend(quad(-2.8, -4.9, -1.2, -4.4, 2.6)); // a canopy
        faces.extend(quad(2.0, -4.9, 3.0, -4.4, 0.25)); // far from the door
        faces.extend([[-2.0, 0.0, -4.6], [-2.0, 0.5, -4.6], [-1.0, 0.0, -4.6]]); // a wall
        let found = step_rects(&faces, [-2.0, -4.5], [0.0, -1.0], 1.0);
        assert_eq!(found.len(), 1);
        let want = [-2.8, -4.9, -1.2, -4.4, 0.25];
        assert!(
            found[0]
                .iter()
                .zip(want)
                .all(|(a, b)| (a - b).abs() < 0.051)
        );
    }

    #[test]
    fn a_thin_rail_on_the_step_is_not_climbed() {
        let mut faces = quad(-2.8, -4.9, -1.2, -4.4, 0.25).to_vec();
        faces.extend(quad(-2.0, -4.9, -1.95, -4.4, 0.6));
        let found = step_rects(&faces, [-2.0, -4.5], [0.0, -1.0], 1.0);
        assert!(found.iter().all(|r| r[4] < 0.26));
    }

    #[test]
    fn a_slanted_face_does_not_cover_its_whole_box() {
        let faces = [[-2.5, 0.3, -5.0], [-1.5, 0.3, -5.0], [-2.5, 0.3, -4.5]];
        let found = step_rects(&faces, [-2.0, -4.5], [0.0, -1.0], 1.0);
        let covers = |x: f32, z: f32| {
            found
                .iter()
                .any(|r| x > r[0] && x < r[2] && z > r[1] && z < r[3])
        };
        assert!(covers(-2.38, -4.88));
        assert!(!covers(-1.62, -4.62));
    }
}
