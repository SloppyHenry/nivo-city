//! Town core: a flat, buildable area around the core center plus every existing street
//! and house of the map (`keep` mask), with a soft transition to the land around it and
//! optional terraces in that transition.

use super::params::Params;
use crate::terrain_tools::grid::{Field, smoothstep};

/// Bits of the keep mask (one byte per cell, built by `LandscapeKeep` in GDScript).
pub const ROAD: u8 = 1;
pub const HOUSE: u8 = 2;
/// Lowest core height above the street level in m (always above the sea).
const MIN_LEVEL: f32 = 2.0;
/// Step height of the terraces in m.
const TERRACE: f32 = 5.0;

/// Core of the map: weight 1 in the core falling to 0 over `blend` m, distance from it.
pub struct Core {
    pub weight: Vec<f32>,
    pub dist: Vec<f32>,
    pub level: f32,
    pub blend: f32,
}

impl Core {
    /// True where the core may not change (erosion, river beds).
    pub fn locked(&self, keep: &[u8], i: usize) -> bool {
        self.weight[i] > 0.5 || keep.get(i).is_some_and(|k| *k != 0)
    }
}

/// Finds the core on the relief `h`; its height is `p.level` or else the mean of the core
/// cells (at least [`MIN_LEVEL`]).
pub fn build(f: &Field, p: &Params, keep: &[u8], h: &[f32]) -> Core {
    let n = f.len();
    let mut seed = vec![false; n];
    let (mut sum, mut count) = (0.0f64, 0usize);
    for iz in 0..f.rows {
        for ix in 0..f.cols {
            let i = f.idx(ix, iz);
            let (x, z) = f.center(ix, iz);
            let d = ((x - p.center.0).powi(2) + (z - p.center.1).powi(2)).sqrt();
            if (p.city > 0.0 && d <= p.city) || keep.get(i).is_some_and(|k| *k != 0) {
                seed[i] = true;
                sum += h[i] as f64;
                count += 1;
            }
        }
    }
    let blend = 150.0 + 0.25 * p.city;
    let dist = distance(f, &seed);
    let weight = if count == 0 {
        vec![0.0; n]
    } else {
        dist.iter()
            .map(|d| 1.0 - smoothstep(0.0, blend, *d))
            .collect()
    };
    let level = match (p.level, count) {
        (Some(l), _) => l,
        (None, 0) => MIN_LEVEL,
        (None, _) => ((sum / count as f64) as f32).max(MIN_LEVEL),
    };
    Core {
        weight,
        dist,
        level,
        blend,
    }
}

/// Mean present height (`current`) of the kept cells; `None` without any.
pub fn keep_level(current: &[f32], keep: &[u8]) -> Option<f32> {
    let (mut sum, mut n) = (0.0f64, 0usize);
    for (h, k) in current.iter().zip(keep) {
        if *k != 0 {
            sum += *h as f64;
            n += 1;
        }
    }
    (n > 0).then(|| (sum / n as f64) as f32)
}

/// Pulls the heights onto the core level (flat inside, soft around) and lays terraces
/// into the transition ring.
pub fn apply(h: &mut [f32], core: &Core, terraces: f32) {
    for (i, v) in h.iter_mut().enumerate() {
        let w = core.weight[i];
        let d = core.dist[i];
        if terraces > 0.0 && w < 1.0 {
            let band = smoothstep(0.0, core.blend * 0.3, d)
                * (1.0 - smoothstep(core.blend * 1.5, core.blend * 3.0, d));
            let t = (*v - core.level) / TERRACE;
            let (q, fr) = (t.floor(), t - t.floor());
            let stepped = core.level + (q + smoothstep(0.3, 0.7, fr)) * TERRACE;
            *v += (stepped - *v) * terraces * band;
        }
        *v += (core.level - *v) * w;
    }
}

/// Distance in m of every cell from the nearest `seed` cell (two-pass chamfer);
/// infinite without any seed.
pub fn distance(f: &Field, seed: &[bool]) -> Vec<f32> {
    let (cols, rows) = (f.cols, f.rows);
    let (a, b) = (f.cell, f.cell * std::f32::consts::SQRT_2);
    let mut d: Vec<f32> = seed
        .iter()
        .map(|s| if *s { 0.0 } else { f32::INFINITY })
        .collect();
    let fwd = [(-1, 0, a), (0, -1, a), (-1, -1, b), (1, -1, b)];
    let back = [(1, 0, a), (0, 1, a), (1, 1, b), (-1, 1, b)];
    for (pass, steps) in [fwd, back].iter().enumerate() {
        for k in 0..rows {
            let iz = if pass == 0 { k } else { rows - 1 - k };
            for j in 0..cols {
                let ix = if pass == 0 { j } else { cols - 1 - j };
                let i = f.idx(ix, iz);
                for &(dx, dz, c) in steps {
                    let (nx, nz) = (ix + dx, iz + dz);
                    if nx >= 0 && nz >= 0 && nx < cols && nz < rows {
                        d[i] = d[i].min(d[f.idx(nx, nz)] + c);
                    }
                }
            }
        }
    }
    d
}
