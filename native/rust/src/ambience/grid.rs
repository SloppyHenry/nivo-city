//! Coarse sound grid of the map: district kind and water / green / busy-road flags per cell.

use super::{KINDS, Kind};

/// Flag bits per cell.
const WATER: u8 = 1;
const GREEN: u8 = 2;
const BUSY: u8 = 4;
const RAIL: u8 = 8;

/// What the listener's surroundings consist of (weighted shares 0..1).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Sample {
    /// Share of each district kind ([`Kind`] index); sums to 1.
    pub kinds: [f32; KINDS],
    pub water: f32,
    pub green: f32,
    pub busy: f32,
    pub rail: f32,
}

/// Raster of the map in square cells.
pub struct SoundGrid {
    origin: (f32, f32),
    cell: f32,
    cols: usize,
    rows: usize,
    kind: Vec<u8>,
    flags: Vec<u8>,
}

impl SoundGrid {
    /// Empty grid over the rectangle `(x0, z0)`–`(x1, z1)`, all outskirts.
    pub fn new(x0: f32, z0: f32, x1: f32, z1: f32, cell: f32) -> SoundGrid {
        let cell = cell.max(1.0);
        let cols = (((x1 - x0) / cell).ceil().max(1.0) as usize).min(4096);
        let rows = (((z1 - z0) / cell).ceil().max(1.0) as usize).min(4096);
        SoundGrid {
            origin: (x0, z0),
            cell,
            cols,
            rows,
            kind: vec![Kind::Outskirts as u8; cols * rows],
            flags: vec![0; cols * rows],
        }
    }

    fn center(&self, c: usize, r: usize) -> (f32, f32) {
        (
            self.origin.0 + (c as f32 + 0.5) * self.cell,
            self.origin.1 + (r as f32 + 0.5) * self.cell,
        )
    }

    /// Cell range covering the box, clamped to the grid.
    fn range(&self, x0: f32, z0: f32, x1: f32, z1: f32) -> (usize, usize, usize, usize) {
        let f = |v: f32, o: f32, n: usize| {
            ((v - o) / self.cell).floor().clamp(0.0, n as f32 - 1.0) as usize
        };
        (
            f(x0, self.origin.0, self.cols),
            f(z0, self.origin.1, self.rows),
            f(x1, self.origin.0, self.cols),
            f(z1, self.origin.1, self.rows),
        )
    }

    /// Marks the area `poly` (closed outline) with `kind`; cells already claimed by an
    /// earlier area keep theirs (the first area wins, as with the city quarters).
    pub fn paint_area(&mut self, poly: &[(f32, f32)], kind: Kind) {
        self.each_in_polygon(poly, |g, i| {
            if g.kind[i] == Kind::Outskirts as u8 {
                g.kind[i] = kind as u8;
            }
        });
    }

    /// Water / green inside an outline (lakes, canal, green spaces).
    pub fn paint_water(&mut self, poly: &[(f32, f32)]) {
        self.each_in_polygon(poly, |g, i| g.flags[i] |= WATER);
    }

    pub fn paint_green(&mut self, poly: &[(f32, f32)]) {
        self.each_in_polygon(poly, |g, i| g.flags[i] |= GREEN);
    }

    /// A river: polyline with half width `half` in metres.
    pub fn paint_water_line(&mut self, line: &[(f32, f32)], half: f32) {
        self.each_near_line(line, half, WATER);
    }

    /// A main road: polyline with half width `half`.
    pub fn paint_busy_line(&mut self, line: &[(f32, f32)], half: f32) {
        self.each_near_line(line, half, BUSY);
    }

    /// Railway tracks.
    pub fn paint_rail_line(&mut self, line: &[(f32, f32)], half: f32) {
        self.each_near_line(line, half, RAIL);
    }

    /// Single water / green point (cells of a height field), e.g. sea or forest cells.
    pub fn mark_point(&mut self, x: f32, z: f32, water: bool, green: bool) {
        let (c, r, _, _) = self.range(x, z, x, z);
        let i = r * self.cols + c;
        if water {
            self.flags[i] |= WATER;
        }
        if green {
            self.flags[i] |= GREEN;
        }
    }

    fn each_in_polygon(&mut self, poly: &[(f32, f32)], mut f: impl FnMut(&mut SoundGrid, usize)) {
        if poly.len() < 3 {
            return;
        }
        let (mut x0, mut z0, mut x1, mut z1) = (f32::MAX, f32::MAX, f32::MIN, f32::MIN);
        for &(x, z) in poly {
            x0 = x0.min(x);
            z0 = z0.min(z);
            x1 = x1.max(x);
            z1 = z1.max(z);
        }
        let (c0, r0, c1, r1) = self.range(x0, z0, x1, z1);
        for r in r0..=r1 {
            for c in c0..=c1 {
                let p = self.center(c, r);
                if inside(poly, p) {
                    f(self, r * self.cols + c);
                }
            }
        }
    }

    fn each_near_line(&mut self, line: &[(f32, f32)], half: f32, bit: u8) {
        for w in line.windows(2) {
            let (a, b) = (w[0], w[1]);
            let pad = half + self.cell;
            let (c0, r0, c1, r1) = self.range(
                a.0.min(b.0) - pad,
                a.1.min(b.1) - pad,
                a.0.max(b.0) + pad,
                a.1.max(b.1) + pad,
            );
            for r in r0..=r1 {
                for c in c0..=c1 {
                    if seg_dist(self.center(c, r), a, b) <= half + self.cell * 0.5 {
                        self.flags[r * self.cols + c] |= bit;
                    }
                }
            }
        }
    }

    /// Surroundings of `(x, z)`: cells within `radius`, weighted by a linear fall-off so
    /// the shares change smoothly while walking or driving across a border.
    pub fn sample(&self, x: f32, z: f32, radius: f32) -> Sample {
        let mut s = Sample::default();
        let radius = radius.max(self.cell);
        let (c0, r0, c1, r1) = self.range(x - radius, z - radius, x + radius, z + radius);
        let mut total = 0.0;
        for r in r0..=r1 {
            for c in c0..=c1 {
                let (px, pz) = self.center(c, r);
                let d = ((px - x).powi(2) + (pz - z).powi(2)).sqrt();
                if d > radius {
                    continue;
                }
                let w = 1.0 - d / radius * 0.8;
                let i = r * self.cols + c;
                s.kinds[self.kind[i] as usize] += w;
                let fl = self.flags[i];
                s.water += if fl & WATER != 0 { w } else { 0.0 };
                s.green += if fl & GREEN != 0 { w } else { 0.0 };
                s.busy += if fl & BUSY != 0 { w } else { 0.0 };
                s.rail += if fl & RAIL != 0 { w } else { 0.0 };
                total += w;
            }
        }
        // Far outside the grid (no cell in reach): outskirts.
        if total <= 0.0 {
            s.kinds[Kind::Outskirts as usize] = 1.0;
            return s;
        }
        for k in s.kinds.iter_mut() {
            *k /= total;
        }
        s.water /= total;
        s.green /= total;
        s.busy /= total;
        s.rail /= total;
        s
    }
}

/// Even-odd point in polygon.
fn inside(poly: &[(f32, f32)], p: (f32, f32)) -> bool {
    let mut odd = false;
    let mut j = poly.len() - 1;
    for i in 0..poly.len() {
        let (a, b) = (poly[i], poly[j]);
        if (a.1 > p.1) != (b.1 > p.1) && p.0 < (b.0 - a.0) * (p.1 - a.1) / (b.1 - a.1) + a.0 {
            odd = !odd;
        }
        j = i;
    }
    odd
}

fn seg_dist(p: (f32, f32), a: (f32, f32), b: (f32, f32)) -> f32 {
    let (dx, dz) = (b.0 - a.0, b.1 - a.1);
    let len2 = dx * dx + dz * dz;
    let t = if len2 > 0.0 {
        (((p.0 - a.0) * dx + (p.1 - a.1) * dz) / len2).clamp(0.0, 1.0)
    } else {
        0.0
    };
    ((p.0 - a.0 - t * dx).powi(2) + (p.1 - a.1 - t * dz).powi(2)).sqrt()
}
