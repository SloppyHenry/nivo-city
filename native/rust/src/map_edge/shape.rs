//! The terrain step "Kartenrand": changes only a strip of `width` meters along the border of
//! the height grid, so the world ends in sea, mountains or a hazy plain instead of an edge.

use crate::terrain_tools::grid::{Field, free, lerp, smoothstep};

/// Ground below the sea level at the very border (m); deep enough for open water.
pub const SEA_FLOOR: f32 = -6.0;
/// Highest rise of the mountains at the border (m), before the noise.
pub const MOUNTAIN_RISE: f32 = 90.0;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Kind {
    Meer,
    Berge,
    Dunst,
}

impl Kind {
    pub fn from_name(name: &str) -> Option<Kind> {
        match name {
            "meer" => Some(Kind::Meer),
            "berge" => Some(Kind::Berge),
            "dunst" => Some(Kind::Dunst),
            _ => None,
        }
    }
}

/// Distance (m) from the center of cell (ix, iz) to the nearest grid border.
pub fn border_distance(f: &Field, ix: i32, iz: i32) -> f32 {
    let x = ix.min(f.cols - 1 - ix) as f32;
    let z = iz.min(f.rows - 1 - iz) as f32;
    (x.min(z) + 0.5) * f.cell
}

/// 0 at the inner end of the strip, 1 at the border; `None` outside the strip.
fn weight(f: &Field, ix: i32, iz: i32, width: f32) -> Option<f32> {
    let d = border_distance(f, ix, iz);
    if d >= width {
        return None;
    }
    // The outermost cells (center half a cell inside) reach the full target.
    let inner = (d - 0.5 * f.cell).max(0.0);
    Some(smoothstep(0.0, 1.0, 1.0 - inner / width))
}

/// Shapes the border strip of `h` (cells under roads stay: a causeway into the sea, a pass
/// through the mountains). Cells farther than `width` from the border never change.
pub fn shape(h: &mut [f32], f: &Field, locked: &[u8], kind: Kind, width: f32, seed: u32) {
    if !f.fits(h.len()) || width <= 0.0 {
        return;
    }
    let base = if kind == Kind::Dunst {
        inner_mean(h, f, width)
    } else {
        0.0
    };
    for iz in 0..f.rows {
        for ix in 0..f.cols {
            let Some(s) = weight(f, ix, iz, width) else {
                continue;
            };
            let i = f.idx(ix, iz);
            if !free(locked, i) {
                continue;
            }
            let (x, z) = f.center(ix, iz);
            h[i] = f.clamp(match kind {
                Kind::Meer => lerp(h[i], SEA_FLOOR, s),
                Kind::Berge => {
                    h[i] + MOUNTAIN_RISE * s.powf(1.5) * (0.55 + 0.45 * noise(x, z, seed))
                }
                Kind::Dunst => lerp(h[i], base, s),
            });
        }
    }
}

/// Mean height of the cells right inside the strip (the plain continues at that height).
fn inner_mean(h: &[f32], f: &Field, width: f32) -> f32 {
    let (mut sum, mut n) = (0.0_f64, 0_u32);
    for iz in 0..f.rows {
        for ix in 0..f.cols {
            let d = border_distance(f, ix, iz);
            if d >= width && d < width + f.cell {
                sum += f64::from(h[f.idx(ix, iz)]);
                n += 1;
            }
        }
    }
    if n == 0 {
        0.0
    } else {
        (sum / f64::from(n)) as f32
    }
}

/// Smooth value noise 0..1 (two octaves, ~300 m and ~110 m) from the seed.
pub fn noise(x: f32, z: f32, seed: u32) -> f32 {
    0.65 * value(x / 300.0, z / 300.0, seed) + 0.35 * value(x / 110.0, z / 110.0, seed ^ 0x9e37)
}

fn value(u: f32, v: f32, seed: u32) -> f32 {
    let (iu, iv) = (u.floor(), v.floor());
    let (fu, fv) = (u - iu, v - iv);
    let c = |a: f32, b: f32| hash(a as i32, b as i32, seed);
    let top = lerp(c(iu, iv), c(iu + 1.0, iv), smoothstep(0.0, 1.0, fu));
    let bottom = lerp(
        c(iu, iv + 1.0),
        c(iu + 1.0, iv + 1.0),
        smoothstep(0.0, 1.0, fu),
    );
    lerp(top, bottom, smoothstep(0.0, 1.0, fv))
}

fn hash(a: i32, b: i32, seed: u32) -> f32 {
    let mut n = (a as u32).wrapping_mul(0x27d4_eb2d) ^ (b as u32).wrapping_mul(0x1656_67b1) ^ seed;
    n = (n ^ (n >> 15)).wrapping_mul(0x85eb_ca6b);
    n ^= n >> 13;
    (n & 0xffff) as f32 / 65535.0
}
