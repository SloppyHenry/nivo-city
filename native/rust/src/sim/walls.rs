//! Building walls for bodies that move freely (people thrown by a car, sliding wrecks).
//!
//! The footprints are cut into wall segments and sorted into a grid. A body is a circle; it
//! moves in sub-steps no longer than half its radius and is pushed out of every wall it
//! touches after each, so it can neither tunnel through a thin wall nor come out on the far
//! side of a building. What it touched comes back as the wall's outward normal.

use std::collections::HashMap;

/// Grid cell (m): a few segments per cell for streets of houses.
const CELL: f32 = 8.0;

#[derive(Default, Clone)]
pub struct Walls {
    segs: Vec<([f32; 2], [f32; 2], u32)>,
    polys: Vec<Vec<[f32; 2]>>,
    /// Bounds of each footprint: min x, min z, max x, max z.
    boxes: Vec<[f32; 4]>,
    cells: HashMap<(i32, i32), Vec<u32>>,
}

/// Where a moving body ended and the wall it pressed against (outward normal), if any.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Moved {
    pub at: [f32; 2],
    pub wall: Option<[f32; 2]>,
}

fn cell(v: f32) -> i32 {
    (v / CELL).floor() as i32
}

fn sub(a: [f32; 2], b: [f32; 2]) -> [f32; 2] {
    [a[0] - b[0], a[1] - b[1]]
}

fn dot(a: [f32; 2], b: [f32; 2]) -> f32 {
    a[0] * b[0] + a[1] * b[1]
}

fn len(v: [f32; 2]) -> f32 {
    dot(v, v).sqrt()
}

fn closest(p: [f32; 2], a: [f32; 2], b: [f32; 2]) -> [f32; 2] {
    let ab = sub(b, a);
    let l2 = dot(ab, ab);
    let t = if l2 > 1e-9 {
        (dot(sub(p, a), ab) / l2).clamp(0.0, 1.0)
    } else {
        0.0
    };
    [a[0] + ab[0] * t, a[1] + ab[1] * t]
}

fn in_poly(p: [f32; 2], poly: &[[f32; 2]]) -> bool {
    let mut inside = false;
    let mut j = poly.len() - 1;
    for i in 0..poly.len() {
        let (a, b) = (poly[i], poly[j]);
        if (a[1] > p[1]) != (b[1] > p[1])
            && p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]
        {
            inside = !inside;
        }
        j = i;
    }
    inside
}

impl Walls {
    pub fn is_empty(&self) -> bool {
        self.polys.is_empty()
    }

    pub fn clear(&mut self) {
        *self = Self::default();
    }

    /// Adds one footprint (xz ring, either winding); fewer than three points are skipped.
    pub fn add(&mut self, poly: &[[f32; 2]]) {
        if poly.len() < 3 {
            return;
        }
        let pid = self.polys.len() as u32;
        self.polys.push(poly.to_vec());
        let start = [f32::MAX, f32::MAX, f32::MIN, f32::MIN];
        self.boxes.push(poly.iter().fold(start, |b, p| {
            [
                b[0].min(p[0]),
                b[1].min(p[1]),
                b[2].max(p[0]),
                b[3].max(p[1]),
            ]
        }));
        for i in 0..poly.len() {
            let (a, b) = (poly[i], poly[(i + 1) % poly.len()]);
            let id = self.segs.len() as u32;
            self.segs.push((a, b, pid));
            for cz in cell(a[1].min(b[1]))..=cell(a[1].max(b[1])) {
                for cx in cell(a[0].min(b[0]))..=cell(a[0].max(b[0])) {
                    self.cells.entry((cx, cz)).or_default().push(id);
                }
            }
        }
    }

    /// Segments near `p` within `r`, without repeats.
    fn near(&self, p: [f32; 2], r: f32, out: &mut Vec<u32>) {
        out.clear();
        for cz in cell(p[1] - r)..=cell(p[1] + r) {
            for cx in cell(p[0] - r)..=cell(p[0] + r) {
                if let Some(ids) = self.cells.get(&(cx, cz)) {
                    for &id in ids {
                        if !out.contains(&id) {
                            out.push(id);
                        }
                    }
                }
            }
        }
    }

    /// Whether `p` lies inside a footprint, however deep.
    pub fn inside(&self, p: [f32; 2]) -> bool {
        self.polys.iter().zip(&self.boxes).any(|(poly, b)| {
            p[0] >= b[0] && p[0] <= b[2] && p[1] >= b[1] && p[1] <= b[3] && in_poly(p, poly)
        })
    }

    /// The nearest wall to `p` within `r`: (outward normal, distance; negative inside).
    pub fn nearest(&self, p: [f32; 2], r: f32) -> Option<([f32; 2], f32)> {
        let mut ids = Vec::new();
        self.near(p, r, &mut ids);
        let mut best: Option<([f32; 2], f32)> = None;
        for id in ids {
            let (a, b, pid) = self.segs[id as usize];
            let c = closest(p, a, b);
            let d = sub(p, c);
            let mut l = len(d);
            if l > r || best.is_some_and(|(_, bl)| bl.abs() <= l) {
                continue;
            }
            let mut n = if l > 1e-5 {
                [d[0] / l, d[1] / l]
            } else {
                let e = sub(b, a);
                let el = len(e).max(1e-6);
                [e[1] / el, -e[0] / el]
            };
            if in_poly(p, &self.polys[pid as usize]) {
                n = [-n[0], -n[1]];
                l = -l;
            }
            best = Some((n, l));
        }
        best
    }

    /// `p` pushed out of every wall so a circle of radius `r` fits; the last wall touched.
    pub fn push_out(&self, p: [f32; 2], r: f32) -> Moved {
        let mut q = p;
        let mut wall = None;
        for _ in 0..4 {
            // Searched wider than r: a point that got inside still finds its way out.
            match self.nearest(q, r + 2.0) {
                Some((n, d)) if d < r => {
                    q = [q[0] + n[0] * (r - d), q[1] + n[1] * (r - d)];
                    wall = Some(n);
                }
                _ => break,
            }
        }
        Moved { at: q, wall }
    }

    /// A circle of radius `r` moved from `from` towards `to`, stopping at walls and sliding
    /// along them.
    pub fn slide(&self, from: [f32; 2], to: [f32; 2], r: f32) -> Moved {
        if self.is_empty() {
            return Moved { at: to, wall: None };
        }
        let d = sub(to, from);
        let steps = ((len(d) / (r * 0.5)).ceil() as usize).clamp(1, 64);
        let step = [d[0] / steps as f32, d[1] / steps as f32];
        let mut at = from;
        let mut wall = None;
        for _ in 0..steps {
            let m = self.push_out([at[0] + step[0], at[1] + step[1]], r);
            at = m.at;
            wall = m.wall.or(wall);
        }
        if wall.is_none() {
            at = to;
        }
        Moved { at, wall }
    }

    /// How far a body of radius `r` gets from `from` towards `to` (0..1 of the way).
    pub fn reach(&self, from: [f32; 2], to: [f32; 2], r: f32) -> f32 {
        let total = len(sub(to, from));
        if total < 1e-5 {
            return 1.0;
        }
        let m = self.slide(from, to, r);
        if m.wall.is_none() {
            return 1.0;
        }
        let got = dot(sub(m.at, from), sub(to, from)) / (total * total);
        got.clamp(0.0, 1.0)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A 10 m house from x 2 to 12 (z -5..5).
    fn house() -> Walls {
        let mut w = Walls::default();
        w.add(&[[2.0, -5.0], [12.0, -5.0], [12.0, 5.0], [2.0, 5.0]]);
        w
    }

    #[test]
    fn stops_at_the_facade() {
        let m = house().slide([0.0, 0.0], [20.0, 0.0], 0.3);
        assert!((m.at[0] - 1.7).abs() < 0.02, "{:?}", m.at);
        let n = m.wall.unwrap();
        assert!(n[0] < -0.99);
    }

    #[test]
    fn slides_along_the_wall() {
        let m = house().slide([0.0, 0.0], [4.0, 3.0], 0.3);
        assert!(m.at[0] <= 1.71);
        assert!(m.at[1] > 2.5, "{:?}", m.at);
    }

    #[test]
    fn a_point_inside_goes_out_the_near_side() {
        let m = house().push_out([2.4, 0.0], 0.3);
        assert!((m.at[0] - 1.7).abs() < 0.02, "{:?}", m.at);
    }

    #[test]
    fn free_room_is_untouched() {
        let m = house().slide([0.0, 0.0], [-5.0, 1.0], 0.3);
        assert_eq!(
            m,
            Moved {
                at: [-5.0, 1.0],
                wall: None
            }
        );
        assert_eq!(house().reach([0.0, 0.0], [-3.0, 0.0], 0.3), 1.0);
        assert!(house().reach([0.0, 0.0], [3.4, 0.0], 0.3) < 0.55);
    }
}
