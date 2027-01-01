//! Ground plan of a large model: what of it stands within reach of a walker or a car, as simple
//! polygons. Courts and passages stay free, so does everything below cables and bridge decks.
//! [`super::shapes`] does the same for street furniture with a handful of boxes.

use super::shapes::clip;
use crate::plan_geo::area;

type P = [f32; 2];

/// Raster cell (m).
const CELL: f32 = 0.25;
/// Half width (m) a passage needs; what is narrower counts as closed.
const REACH: f32 = 0.75;
/// Smallest court under the open sky (m²) that nobody can get into.
const COURT: f32 = 30.0;
/// Covered ground from this size (m²) is a hall and closed when less than this share of its rim
/// leads outside: an open gate, or a wall left out where another house is meant to join.
const HALL: f32 = 300.0;
const GATE: f32 = 0.2;
/// Smaller things (m²) are left out.
const SMALL: f32 = 0.2;
/// A corner may be off by this much (m): enough for the steps of a slanted wall, then less and
/// less for thin things that would lose more than [`LOST`] of their area.
const BENDS: [f32; 3] = [0.36, 0.23, 0.1];
const LOST: f32 = 0.2;

struct Raster {
    n: [usize; 2],
    from: P,
}

impl Raster {
    /// Room for `faces` with a free rim. The lines lie beside the grid the models are built in,
    /// so that rounding does not decide about a cell.
    fn around(faces: &[[f32; 3]]) -> Self {
        let (mut a, mut b) = ([f32::MAX; 2], [f32::MIN; 2]);
        for p in faces {
            a = [a[0].min(p[0]), a[1].min(p[2])];
            b = [b[0].max(p[0]), b[1].max(p[2])];
        }
        let from = a.map(|v| (v / CELL).floor() * CELL - REACH - 2.0 * CELL - 0.06);
        let n = [0, 1].map(|k| ((b[k] - from[k] + REACH) / CELL).ceil() as usize + 3);
        Raster { n, from }
    }

    fn len(&self) -> usize {
        self.n[0] * self.n[1]
    }

    /// Column and row of `v`, clamped to the raster.
    fn cell(&self, v: f32, k: usize) -> usize {
        (((v - self.from[k]) / CELL).max(0.0) as usize).min(self.n[k] - 1)
    }

    fn middle(&self, i: usize, k: usize) -> f32 {
        self.from[k] + (i as f32 + 0.5) * CELL
    }

    fn sides(&self, c: usize) -> impl Iterator<Item = usize> + use<> {
        let (i, j, w, h) = (c % self.n[0], c / self.n[0], self.n[0], self.n[1]);
        [
            (i > 0).then(|| c - 1),
            (i + 1 < w).then(|| c + 1),
            (j > 0).then(|| c - w),
            (j + 1 < h).then(|| c + w),
        ]
        .into_iter()
        .flatten()
    }

    /// All cells of `free` connected with `start`, taken out of `free`.
    fn flood(&self, free: &mut [bool], start: usize) -> Vec<usize> {
        let mut out = vec![start];
        free[start] = false;
        let mut at = 0;
        while at < out.len() {
            for c in self.sides(out[at]) {
                if free[c] {
                    free[c] = false;
                    out.push(c);
                }
            }
            at += 1;
        }
        out
    }

    /// `cells` with everything up to [`REACH`] around them.
    fn grown(&self, cells: &[bool]) -> Vec<bool> {
        let r = (REACH / CELL) as isize;
        let mut out = cells.to_vec();
        for (c, _) in cells.iter().enumerate().filter(|(_, on)| **on) {
            let (i, j) = ((c % self.n[0]) as isize, (c / self.n[0]) as isize);
            for dj in -r..=r {
                for di in -r..=r {
                    let (x, y) = (i + di, j + dj);
                    let inside =
                        x >= 0 && y >= 0 && x < self.n[0] as isize && y < self.n[1] as isize;
                    if inside && di * di + dj * dj <= r * r {
                        out[y as usize * self.n[0] + x as usize] = true;
                    }
                }
            }
        }
        out
    }
}

/// Ground plan of the triangles `faces` between the heights `lo` and `hi`: simple polygons
/// (x, z) without holes. A ring around a court comes in several pieces.
pub fn ground_plan(faces: &[[f32; 3]], lo: f32, hi: f32) -> Vec<Vec<P>> {
    if faces.len() < 3 {
        return Vec::new();
    }
    let r = Raster::around(faces);
    let mut solid = solid_cells(&r, faces, lo, hi);
    close_corners(&mut solid, r.n);
    let mut out = Vec::new();
    for c in 0..solid.len() {
        if solid[c] {
            let part = r.flood(&mut solid, c);
            whole(&r, part, &mut out);
        }
    }
    out
}

/// Cells nobody can stand in.
fn solid_cells(r: &Raster, faces: &[[f32; 3]], lo: f32, hi: f32) -> Vec<bool> {
    let mut wall = vec![false; r.len()];
    let mut roof = vec![false; r.len()];
    for t in faces.as_chunks::<3>().0 {
        draw(r, &clip(&clip(t, lo, 1.0), -hi, -1.0), &mut wall);
        if t.iter().any(|p| p[1] > hi) {
            cover(r, t, &mut roof);
        }
    }
    let mut free: Vec<bool> = r.grown(&wall).iter().map(|w| !w).collect();
    let mut open = vec![false; r.len()];
    let mut enter = |free: &mut [bool], c: usize| {
        for c in r.flood(free, c) {
            open[c] = true;
        }
    };
    enter(&mut free, 0);
    let mut sky: Vec<bool> = free.iter().zip(&roof).map(|(f, r)| *f && !r).collect();
    for c in 0..sky.len() {
        if sky[c] {
            let court = r.flood(&mut sky, c);
            if free[c] && court.len() as f32 * CELL * CELL >= COURT {
                enter(&mut free, c);
            }
        }
    }
    close_halls(r, &mut open, &roof);
    let open = r.grown(&open);
    wall.iter().zip(open).map(|(w, o)| *w || !o).collect()
}

/// Takes the halls ([`HALL`]) out of the `open` cells.
fn close_halls(r: &Raster, open: &mut [bool], roof: &[bool]) {
    let mut below: Vec<bool> = open.iter().zip(roof).map(|(o, r)| *o && *r).collect();
    for c in 0..below.len() {
        if !below[c] {
            continue;
        }
        let hall = r.flood(&mut below, c);
        if (hall.len() as f32) * CELL * CELL < HALL {
            continue;
        }
        let rim = || hall.iter().flat_map(|c| r.sides(*c));
        let sky = rim().filter(|c| open[*c] && !roof[*c]).count() as f32;
        let wall = rim().filter(|c| !open[*c]).count() as f32;
        if sky < GATE * (sky + wall) {
            for c in &hall {
                open[*c] = false;
            }
        }
    }
}

/// Draws the outline of `poly`.
fn draw(r: &Raster, poly: &[[f32; 3]], cells: &mut [bool]) {
    for i in 0..poly.len() {
        let (p, q) = (poly[i], poly[(i + 1) % poly.len()]);
        let (dx, dz) = (q[0] - p[0], q[2] - p[2]);
        let steps = ((dx * dx + dz * dz).sqrt() / (CELL * 0.4)).ceil().max(1.0);
        for s in 0..=steps as usize {
            let t = s as f32 / steps;
            let (i, j) = (r.cell(p[0] + dx * t, 0), r.cell(p[2] + dz * t, 1));
            cells[j * r.n[0] + i] = true;
        }
    }
}

/// Marks the cells whose middle lies below the triangle `t`.
fn cover(r: &Raster, t: &[[f32; 3]; 3], cells: &mut [bool]) {
    let side = |a: [f32; 3], b: [f32; 3], x: f32, z: f32| {
        (b[0] - a[0]) * (z - a[2]) - (b[2] - a[2]) * (x - a[0])
    };
    if side(t[0], t[1], t[2][0], t[2][2]).abs() < 1e-6 {
        return;
    }
    let low = |k: usize| t.iter().map(|p| p[k]).fold(f32::MAX, f32::min);
    let high = |k: usize| t.iter().map(|p| p[k]).fold(f32::MIN, f32::max);
    for j in r.cell(low(2), 1)..=r.cell(high(2), 1) {
        for i in r.cell(low(0), 0)..=r.cell(high(0), 0) {
            let (x, z) = (r.middle(i, 0), r.middle(j, 1));
            let s = [0, 1, 2].map(|k| side(t[k], t[(k + 1) % 3], x, z));
            if s.iter().all(|v| *v >= 0.0) || s.iter().all(|v| *v <= 0.0) {
                cells[j * r.n[0] + i] = true;
            }
        }
    }
}

/// Fills cells where two solid ones touch only at a corner, so that every outline is simple.
fn close_corners(solid: &mut [bool], n: [usize; 2]) {
    let mut again = true;
    while again {
        again = false;
        for j in 0..n[1] - 1 {
            for i in 0..n[0] - 1 {
                let c = j * n[0] + i;
                let (a, b, d, e) = (solid[c], solid[c + 1], solid[c + n[0]], solid[c + n[0] + 1]);
                if a == e && b == d && a != b {
                    solid[if a { c + 1 } else { c }] = true;
                    again = true;
                }
            }
        }
    }
}

/// Adds the outline of the connected cells `part`; around a hole they are cut in two first.
fn whole(r: &Raster, part: Vec<usize>, out: &mut Vec<Vec<P>>) {
    let mut todo = vec![part];
    while let Some(part) = todo.pop() {
        if (part.len() as f32) * CELL * CELL < SMALL {
            continue;
        }
        let Some(cut) = hole(r, &part) else {
            out.push(outline(r, &part));
            continue;
        };
        for left in [true, false] {
            let mut half = vec![false; r.len()];
            for c in part.iter().filter(|c| (*c % r.n[0] < cut) == left) {
                half[*c] = true;
            }
            for c in &part {
                if half[*c] {
                    todo.push(r.flood(&mut half, *c));
                }
            }
        }
    }
}

/// Column through the middle of a hole in `part`.
fn hole(r: &Raster, part: &[usize]) -> Option<usize> {
    let mut free = vec![true; r.len()];
    for c in part {
        free[*c] = false;
    }
    r.flood(&mut free, 0);
    let start = free.iter().position(|f| *f)?;
    let cells = r.flood(&mut free, start);
    let columns = || cells.iter().map(|c| c % r.n[0]);
    Some((columns().min()? + columns().max()? + 1).div_ceil(2))
}

/// Outline of the cells `part` (connected, without holes), straightened.
fn outline(r: &Raster, part: &[usize]) -> Vec<P> {
    let w = r.n[0] + 1;
    let mut on = vec![false; r.len()];
    for c in part {
        on[*c] = true;
    }
    // Corner to the next corner, the cells on the same side all the way.
    let mut next = std::collections::HashMap::new();
    for c in part {
        let (i, j) = (c % r.n[0], c / r.n[0]);
        let k = j * w + i;
        let mut edge = |free: bool, a: usize, b: usize| {
            if free {
                next.insert(a, b);
            }
        };
        edge(!on[c - r.n[0]], k, k + 1);
        edge(!on[c + 1], k + 1, k + w + 1);
        edge(!on[c + r.n[0]], k + w + 1, k + w);
        edge(!on[c - 1], k + w, k);
    }
    let start = part.iter().min().map_or(0, |c| c / r.n[0] * w + c % r.n[0]);
    let (mut ring, mut k) = (Vec::new(), start);
    while let Some(to) = next.remove(&k) {
        ring.push([0, 1].map(|d| r.from[d] + [k % w, k / w][d] as f32 * CELL));
        k = to;
    }
    let keeps = |p: &Vec<P>| (area(p).abs() / area(&ring).abs() - 1.0).abs() < LOST;
    let mut lines = BENDS.iter().map(|bend| straight(&ring, *bend));
    lines.find(keeps).unwrap_or(ring)
}

/// `ring` with the fewest corners that stay within `bend` (Douglas-Peucker).
fn straight(ring: &[P], bend: f32) -> Vec<P> {
    let far = |a: P| {
        let d = |p: &P| (p[0] - a[0]).powi(2) + (p[1] - a[1]).powi(2);
        (0..ring.len())
            .max_by(|x, y| d(&ring[*x]).total_cmp(&d(&ring[*y])))
            .unwrap_or(0)
    };
    let first = far(ring[0]);
    let turned: Vec<P> = (0..=ring.len())
        .map(|i| ring[(first + i) % ring.len()])
        .collect();
    let second = (far(ring[first]) + ring.len() - first) % ring.len();
    let mut keep = vec![false; turned.len()];
    keep[0] = true;
    let mut todo = vec![(0, second), (second, ring.len())];
    while let Some((a, b)) = todo.pop() {
        keep[a] = true;
        let (p, q) = (turned[a], turned[b]);
        let d = [q[0] - p[0], q[1] - p[1]];
        let long = (d[0] * d[0] + d[1] * d[1]).sqrt().max(1e-6);
        let off = |v: P| ((v[0] - p[0]) * d[1] - (v[1] - p[1]) * d[0]).abs() / long;
        let most = (a + 1..b).max_by(|x, y| off(turned[*x]).total_cmp(&off(turned[*y])));
        if let Some(m) = most.filter(|m| off(turned[*m]) > bend) {
            todo.extend([(a, m), (m, b)]);
        }
    }
    let kept = turned.iter().zip(keep).take(ring.len());
    kept.filter(|(_, k)| *k).map(|(p, _)| *p).collect()
}
