//! Terrain below streets. The terrain is drawn as a grid of a few meters; between two of its
//! points a triangle may rise above a street that dips or lies at the foot of a slope. Every
//! grid triangle is compared exactly with the street triangles above and below it.

/// Point (x, y, z), y up.
pub type P3 = [f64; 3];

/// Grid of terrain heights as drawn, `side`² points from `corner` (x, z), row by row along x.
pub struct Grid<'a> {
    pub h: &'a [f32],
    pub side: usize,
    pub corner: [f64; 2],
    pub step: f64,
}

/// Where the terrain lies above the streets.
#[derive(Default, Clone, Copy, Debug)]
pub struct Found {
    /// Area seen from above (m²): streets compared, and terrain above them.
    pub checked: f64,
    pub above: f64,
    /// Highest place: x, z and how far it stands out.
    pub worst: P3,
}

/// Corner of a clipped piece: place in the grid square (0..1) and terrain minus street.
#[derive(Clone, Copy)]
struct Corner {
    u: f64,
    v: f64,
    d: f64,
}

/// Part of the convex `poly` where `inside` is not negative (it is linear).
fn clip(poly: &[Corner], inside: impl Fn(&Corner) -> f64) -> Vec<Corner> {
    let mut out = Vec::with_capacity(poly.len() + 1);
    for (i, a) in poly.iter().enumerate() {
        let b = &poly[(i + 1) % poly.len()];
        let (da, db) = (inside(a), inside(b));
        if da >= 0.0 {
            out.push(*a);
        }
        if (da >= 0.0) != (db >= 0.0) {
            let t = da / (da - db);
            let mix = |x: f64, y: f64| x + (y - x) * t;
            out.push(Corner {
                u: mix(a.u, b.u),
                v: mix(a.v, b.v),
                d: mix(a.d, b.d),
            });
        }
    }
    out
}

/// Area of `poly` in grid squares.
fn area(poly: &[Corner]) -> f64 {
    let mut sum = 0.0;
    for (i, a) in poly.iter().enumerate() {
        let b = &poly[(i + 1) % poly.len()];
        sum += a.u * b.v - b.u * a.v;
    }
    sum.abs() * 0.5
}

impl Grid<'_> {
    fn at(&self, j: usize, k: usize) -> f64 {
        f64::from(self.h[k * self.side + j])
    }

    /// Terrain at (u, v) of square (j, k) on its lower or upper triangle.
    fn height(&self, j: usize, k: usize, upper: bool, u: f64, v: f64) -> f64 {
        let (b, c) = (self.at(j + 1, k), self.at(j, k + 1));
        if upper {
            let d = self.at(j + 1, k + 1);
            d + (1.0 - u) * (c - d) + (1.0 - v) * (b - d)
        } else {
            let a = self.at(j, k);
            a + u * (b - a) + v * (c - a)
        }
    }

    /// Calls `each` with square, half and common piece for every grid triangle and street
    /// triangle that share an area.
    fn compare(&self, tris: &[[P3; 3]], mut each: impl FnMut(usize, usize, bool, &[Corner])) {
        let last = self.side as f64 - 1.0;
        for t in tris {
            let p = t.map(|q| {
                let x = (q[0] - self.corner[0]) / self.step;
                let z = (q[2] - self.corner[1]) / self.step;
                [x, q[1], z]
            });
            let low = |i: usize| p.iter().map(|q| q[i]).fold(f64::INFINITY, f64::min);
            let high = |i: usize| p.iter().map(|q| q[i]).fold(f64::NEG_INFINITY, f64::max);
            let (x0, x1, z0, z1) = (low(0), high(0), low(2), high(2));
            if !(x1 > 0.0 && z1 > 0.0 && x0 < last && z0 < last) {
                continue;
            }
            for k in z0.max(0.0) as usize..(z1.min(last).ceil() as usize) {
                for j in x0.max(0.0) as usize..(x1.min(last).ceil() as usize) {
                    for upper in [false, true] {
                        let piece = self.piece(&p, j, k, upper);
                        // Touching at a corner or an edge does not count.
                        if area(&piece) > 1e-9 {
                            each(j, k, upper, &piece);
                        }
                    }
                }
            }
        }
    }

    /// Common piece of street triangle `p` (in grid units) and one half of square (j, k).
    fn piece(&self, p: &[P3; 3], j: usize, k: usize, upper: bool) -> Vec<Corner> {
        let start = p.map(|q| {
            let (u, v) = (q[0] - j as f64, q[2] - k as f64);
            Corner {
                u,
                v,
                d: self.height(j, k, upper, u, v) - q[1],
            }
        });
        if upper {
            let a = clip(&start, |c| 1.0 - c.u);
            let b = clip(&a, |c| 1.0 - c.v);
            clip(&b, |c| c.u + c.v - 1.0)
        } else {
            let a = clip(&start, |c| c.u);
            let b = clip(&a, |c| c.v);
            clip(&b, |c| 1.0 - c.u - c.v)
        }
    }

    /// How far each grid point must go down so that the terrain stays `clear` below all `tris`.
    /// Each point only depends on the triangles around it, so neighboring tiles agree on their
    /// common points. Pieces more than `far` below the terrain belong to a tunnel.
    pub fn drops(&self, tris: &[[P3; 3]], clear: f64, far: f64) -> Vec<f32> {
        let mut out = vec![0.0f32; self.side * self.side];
        self.compare(tris, |j, k, upper, piece| {
            let d = piece.iter().map(|c| c.d).fold(f64::NEG_INFINITY, f64::max);
            if d <= -clear || d > far {
                return;
            }
            let drop = (d + clear) as f32;
            let i = k * self.side + j;
            let first = if upper { i + self.side + 1 } else { i };
            for at in [first, i + 1, i + self.side] {
                out[at] = out[at].max(drop);
            }
        });
        out
    }

    /// Counts where the terrain lies more than `least` above `tris`.
    pub fn above(&self, tris: &[[P3; 3]], least: f64, far: f64) -> Found {
        let mut out = Found::default();
        let square = self.step * self.step;
        self.compare(tris, |j, k, _upper, piece| {
            out.checked += area(piece) * square;
            let Some(top) = piece.iter().max_by(|a, b| a.d.total_cmp(&b.d)) else {
                return;
            };
            if top.d <= least || top.d > far {
                return;
            }
            out.above += area(&clip(piece, |c| c.d - least)) * square;
            if top.d > out.worst[2] {
                let x = self.corner[0] + (j as f64 + top.u) * self.step;
                let z = self.corner[1] + (k as f64 + top.v) * self.step;
                out.worst = [x, z, top.d];
            }
        });
        out
    }
}
