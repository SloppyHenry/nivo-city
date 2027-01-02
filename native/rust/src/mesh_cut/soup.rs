//! Triangles with everything the engine draws at a corner, and exact cuts through them.

/// One corner of a triangle.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Corner {
    pub p: [f32; 3],
    pub n: [f32; 3],
    pub uv: [f32; 2],
    pub c: [f32; 4],
}

/// Pieces with less area than this (m²) are dropped.
const CRUMB: f32 = 1e-6;

fn mix<const N: usize>(a: [f32; N], b: [f32; N], t: f32) -> [f32; N] {
    std::array::from_fn(|k| a[k] + (b[k] - a[k]) * t)
}

impl Corner {
    pub fn towards(&self, o: &Self, t: f32) -> Self {
        Self {
            p: mix(self.p, o.p, t),
            n: mix(self.n, o.n, t),
            uv: mix(self.uv, o.uv, t),
            c: mix(self.c, o.c, t),
        }
    }
}

/// Splits the convex polygon `poly` where `side` changes its sign: (positive, negative) part.
pub fn split(poly: &[Corner], side: impl Fn(&Corner) -> f32) -> (Vec<Corner>, Vec<Corner>) {
    let (mut plus, mut minus) = (Vec::new(), Vec::new());
    for (i, a) in poly.iter().enumerate() {
        let b = &poly[(i + 1) % poly.len()];
        let (da, db) = (side(a), side(b));
        if da >= 0.0 {
            plus.push(*a);
        }
        if da <= 0.0 {
            minus.push(*a);
        }
        if da * db < 0.0 {
            // From the same end both times, so neighbours get exactly the same point.
            let m = if da > db {
                a.towards(b, da / (da - db))
            } else {
                b.towards(a, db / (db - da))
            };
            plus.push(m);
            minus.push(m);
        }
    }
    (plus, minus)
}

fn area(a: &Corner, b: &Corner, c: &Corner) -> f32 {
    let u: [f32; 3] = std::array::from_fn(|k| b.p[k] - a.p[k]);
    let v: [f32; 3] = std::array::from_fn(|k| c.p[k] - a.p[k]);
    let n = [
        u[1] * v[2] - u[2] * v[1],
        u[2] * v[0] - u[0] * v[2],
        u[0] * v[1] - u[1] * v[0],
    ];
    0.5 * (n[0] * n[0] + n[1] * n[1] + n[2] * n[2]).sqrt()
}

#[derive(Clone, Debug, Default)]
pub struct Soup {
    pub corners: Vec<Corner>,
    pub index: Vec<i32>,
}

impl Soup {
    pub fn triangles(&self) -> impl Iterator<Item = [Corner; 3]> + '_ {
        let (all, _) = self.index.as_chunks::<3>();
        all.iter().map(|t| t.map(|i| self.corners[i as usize]))
    }

    /// Adds a convex polygon as a fan.
    pub fn add(&mut self, poly: &[Corner]) {
        let first = self.corners.len() as i32;
        let mut used = false;
        for i in 1..poly.len().saturating_sub(1) {
            if area(&poly[0], &poly[i], &poly[i + 1]) > CRUMB {
                let i = i as i32;
                self.index.extend([first, first + i, first + i + 1]);
                used = true;
            }
        }
        if used {
            self.corners.extend_from_slice(poly);
        }
    }

    /// Takes the convex outline `hole` (xz) out of every triangle above or below it.
    pub fn cut(&mut self, hole: &[[f32; 2]]) {
        let turn = shoelace(hole).signum();
        let old = std::mem::take(&mut self.index);
        for t in old.as_chunks::<3>().0 {
            let tri = t.map(|i| self.corners[i as usize]);
            match outside(&tri, hole, turn) {
                Some(parts) => parts.iter().for_each(|p| self.add(p)),
                None => self.index.extend(t),
            }
        }
    }

    /// A single triangle without all of the convex outlines `holes` (xz).
    pub fn left_of(tri: [Corner; 3], holes: &[[[f32; 2]; 3]]) -> Self {
        let mut out = Self {
            corners: tri.to_vec(),
            index: vec![0, 1, 2],
        };
        holes.iter().for_each(|h| out.cut(h));
        out
    }

    /// Whether [`cut`](Self::cut) with `hole` may change anything.
    pub fn touches(&self, hole: &[[f32; 2]]) -> bool {
        let b = bounds(hole.iter().copied());
        self.triangles().any(|t| overlap(&t, &b))
    }
}

fn shoelace(poly: &[[f32; 2]]) -> f32 {
    let next = poly.iter().cycle().skip(1);
    poly.iter()
        .zip(next)
        .map(|(a, b)| a[0] * b[1] - b[0] * a[1])
        .sum()
}

pub fn bounds(points: impl Iterator<Item = [f32; 2]>) -> [f32; 4] {
    points.fold(
        [f32::MAX, f32::MAX, f32::MIN, f32::MIN],
        |[x0, z0, x1, z1], [x, z]| [x0.min(x), z0.min(z), x1.max(x), z1.max(z)],
    )
}

pub fn overlap(t: &[Corner; 3], b: &[f32; 4]) -> bool {
    let a = bounds(t.iter().map(|c| [c.p[0], c.p[2]]));
    a[0] < b[2] && a[2] > b[0] && a[1] < b[3] && a[3] > b[1]
}

/// Side of the edge from `a` to `b` a corner lies on: negative inside an outline of this `turn`.
fn beyond(a: [f32; 2], b: [f32; 2], turn: f32) -> impl Fn(&Corner) -> f32 {
    let d = [b[0] - a[0], b[1] - a[1]];
    move |c| turn * (d[1] * (c.p[0] - a[0]) - d[0] * (c.p[2] - a[1]))
}

/// Part of `tri` within the convex outline `hole` (xz).
pub fn inside(tri: &[Corner; 3], hole: &[[f32; 2]]) -> Vec<Corner> {
    let turn = shoelace(hole).signum();
    let edges = hole.iter().zip(hole.iter().cycle().skip(1));
    edges.fold(tri.to_vec(), |left, (a, b)| {
        split(&left, beyond(*a, *b, turn)).1
    })
}

/// Parts of `tri` outside of `hole`; None if they do not touch.
fn outside(tri: &[Corner; 3], hole: &[[f32; 2]], turn: f32) -> Option<Vec<Vec<Corner>>> {
    if !overlap(tri, &bounds(hole.iter().copied())) {
        return None;
    }
    let mut inside = tri.to_vec();
    let mut out = Vec::new();
    for (i, a) in hole.iter().enumerate() {
        let b = hole[(i + 1) % hole.len()];
        let (rest, within) = split(&inside, beyond(*a, b, turn));
        if within.len() < 3 {
            return None;
        }
        if rest.len() >= 3 {
            out.push(rest);
        }
        inside = within;
    }
    Some(out)
}

/// Adds what of `tri` lies inside the rectangle `r` (x0, z0, x1, z1), or what lies outside.
/// Faces that stand upright are cut like all others; one right on the border is inside.
pub fn by_rect(out: &mut Soup, tri: &[Corner; 3], r: [f32; 4], inside: bool) {
    let mut within = tri.to_vec();
    for (axis, border, turn) in [
        (0, r[0], -1.0),
        (2, r[1], -1.0),
        (0, r[2], 1.0),
        (2, r[3], 1.0),
    ] {
        let beyond = |c: &Corner| turn * (c.p[axis] - border);
        if within.iter().all(|c| beyond(c) <= 0.0) {
            continue;
        }
        let (rest, left) = split(&within, beyond);
        if !inside {
            out.add(&rest);
        }
        within = left;
    }
    if inside {
        out.add(&within);
    }
}
