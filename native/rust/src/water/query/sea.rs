//! Surface of the sea: the painted or low cells of a map that belong to no river, lake or
//! structure. Cells become few large rectangles; the strip of cells around them lies under the
//! banks, so the ground cuts the visible shoreline. Where the sea reaches the border of the map
//! it goes on outside ([`beyond`]).

use super::{SEA, Scene};

/// Gaps in the sea along the border up to this many cells are bridged (a causeway).
const GAP: usize = 10;

/// Cells `x0..x1` by `z0..z1` of the map.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Cells {
    pub x0: i32,
    pub z0: i32,
    pub x1: i32,
    pub z1: i32,
}

/// The sea in a block of cells: the wet ones, the strip under the banks and, for the mirror,
/// one wet cell per part of the block.
#[derive(Default, Debug)]
pub struct Block {
    pub open: Vec<Cells>,
    pub bank: Vec<Cells>,
    pub spots: Vec<(i32, i32)>,
}

impl Scene {
    fn mid(&self, ix: i32, iz: i32) -> (f32, f32) {
        let f = &self.field;
        (
            f.ox + (ix as f32 + 0.5) * f.cell,
            f.oz + (iz as f32 + 0.5) * f.cell,
        )
    }

    fn sea_cell(&self, ix: i32, iz: i32) -> bool {
        let (x, z) = self.mid(ix, iz);
        ix >= 0 && iz >= 0 && ix < self.field.cols && iz < self.field.rows && self.sea_at(x, z)
    }

    /// The sea in the cells `b`; `spot` = edge of the parts for [`Block::spots`] in cells.
    pub fn sea_block(&self, b: Cells, spot: i32) -> Block {
        let f = &self.field;
        let b = Cells {
            x0: b.x0.max(0),
            z0: b.z0.max(0),
            x1: b.x1.min(f.cols),
            z1: b.z1.min(f.rows),
        };
        if b.x0 >= b.x1 || b.z0 >= b.z1 || f.grid().is_none() {
            return Block::default();
        }
        // One cell more on every side: the strip also belongs to the sea next door.
        let w = (b.x1 - b.x0 + 2) as usize;
        let h = (b.z1 - b.z0 + 2) as usize;
        let wet: Vec<bool> = (0..w * h)
            .map(|i| self.sea_cell(b.x0 - 1 + (i % w) as i32, b.z0 - 1 + (i / w) as i32))
            .collect();
        if !wet.iter().any(|v| *v) {
            return Block::default();
        }
        let (n, m) = (w - 2, h - 2);
        let mut open = vec![false; n * m];
        let mut bank = vec![false; n * m];
        for k in 0..m {
            for j in 0..n {
                let c = (k + 1) * w + j + 1;
                if wet[c] {
                    open[k * n + j] = true;
                    continue;
                }
                let near = [c - w, c, c + w]
                    .iter()
                    .any(|r| wet[r - 1] || wet[*r] || wet[r + 1]);
                let (x, z) = self.mid(b.x0 + j as i32, b.z0 + k as i32);
                bank[k * n + j] = near && !self.sample(x, z).wet();
            }
        }
        Block {
            spots: spots(&open, n, spot.max(1) as usize, (b.x0, b.z0)),
            open: rects(&mut open, n, (b.x0, b.z0)),
            bank: rects(&mut bank, n, (b.x0, b.z0)),
        }
    }

    /// Rectangles (x0, z0, x1, z1 in m) outside the map over which the sea at its border goes
    /// on, `reach` m far; they begin `inset` m inside it.
    pub fn sea_beyond(&self, reach: f32, inset: f32) -> Vec<[f32; 4]> {
        let f = &self.field;
        if f.grid().is_none() {
            return Vec::new();
        }
        let (c, r) = (f.cols, f.rows);
        let (x0, z0) = (f.ox + inset, f.oz + inset);
        let x1 = f.ox + c as f32 * f.cell - inset;
        let z1 = f.oz + r as f32 * f.cell - inset;
        let (left, right) = (f.ox - reach, x1 + inset + reach);
        let (top, bottom) = (f.oz - reach, z1 + inset + reach);
        let mut out = Vec::new();
        for (iz, near, far) in [(0, z0, top), (r - 1, z1, bottom)] {
            for (a, b) in runs((0..c).map(|i| self.sea_cell(i, iz)).collect()) {
                let (p, q) = (f.ox + a as f32 * f.cell, f.ox + b as f32 * f.cell);
                out.push([p, near.min(far), q, near.max(far)]);
            }
        }
        for (ix, near, far) in [(0, x0, left), (c - 1, x1, right)] {
            for (a, b) in runs((0..r).map(|k| self.sea_cell(ix, k)).collect()) {
                let (p, q) = (f.oz + a as f32 * f.cell, f.oz + b as f32 * f.cell);
                out.push([near.min(far), p, near.max(far), q]);
            }
        }
        for (ix, x, x2) in [(0, left, x0), (c - 1, x1, right)] {
            for (iz, z, z2) in [(0, top, z0), (r - 1, z1, bottom)] {
                if self.sea_cell(ix, iz) {
                    out.push([x, z, x2, z2]);
                }
            }
        }
        out
    }

    /// true where the sheet of the sea itself is the water ([`Scene::sample`] says [`SEA`]
    /// there, and no river, lake or structure holds it).
    pub fn sea_at(&self, x: f32, z: f32) -> bool {
        let s = self.sample(x, z);
        if !s.wet() || (s.level - SEA).abs() > 1e-3 || self.city_over(x, z).is_some() {
            return false;
        }
        let cell = self.field.cell_index(x, z);
        self.basin_level(x, z).is_none()
            && !cell.is_some_and(|c| self.lake_cells.contains_key(&c))
            && self.river_level(x, z).is_none()
    }
}

/// Stretches of `true` in `wet` (from, to), short gaps bridged.
fn runs(wet: Vec<bool>) -> Vec<(usize, usize)> {
    let mut out: Vec<(usize, usize)> = Vec::new();
    for i in (0..wet.len()).filter(|i| wet[*i]) {
        match out.last_mut() {
            Some(l) if i - l.1 <= GAP => l.1 = i + 1,
            _ => out.push((i, i + 1)),
        }
    }
    out
}

/// Covers the set cells of the grid `m` (`n` wide) with rectangles, every cell once, and
/// clears them; `at` = its first cell on the map.
fn rects(m: &mut [bool], n: usize, at: (i32, i32)) -> Vec<Cells> {
    let mut out = Vec::new();
    let rows = m.len() / n;
    for k in 0..rows {
        for j in 0..n {
            if !m[k * n + j] {
                continue;
            }
            let w = (j..n).take_while(|i| m[k * n + i]).count();
            let h = (k..rows)
                .take_while(|r| m[r * n + j..r * n + j + w].iter().all(|v| *v))
                .count();
            for r in k..k + h {
                m[r * n + j..r * n + j + w].fill(false);
            }
            out.push(Cells {
                x0: at.0 + j as i32,
                z0: at.1 + k as i32,
                x1: at.0 + (j + w) as i32,
                z1: at.1 + (k + h) as i32,
            });
        }
    }
    out
}

/// The set cell nearest to the middle of every part of `per` x `per` cells.
fn spots(m: &[bool], n: usize, per: usize, at: (i32, i32)) -> Vec<(i32, i32)> {
    let mut best = std::collections::BTreeMap::new();
    for i in (0..m.len()).filter(|i| m[*i]) {
        let (j, k) = (i % n, i / n);
        let off = |v: usize| (2 * (v % per) + 1).abs_diff(per);
        let d = off(j) + off(k);
        let e = best.entry((k / per, j / per)).or_insert((d, j, k));
        if d < e.0 {
            *e = (d, j, k);
        }
    }
    best.values()
        .map(|b| (at.0 + b.1 as i32, at.1 + b.2 as i32))
        .collect()
}
