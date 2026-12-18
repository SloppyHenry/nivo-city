//! Height brushes: smoothing with a radius-scaled kernel, slope, plateau and noise.
//! All work in place on `h`, skip locked cells and keep the height limits.

use super::grid::{CellBox, Field, dist, falloff, free, lerp};

/// Share of the half width that a slope sets exactly; outside it blends.
pub const SLOPE_CORE: f32 = 0.6;
/// Share of the radius that a plateau lifts fully to the target height.
pub const PLATEAU_CORE: f32 = 0.5;
/// Share of the radius in which noise has full amplitude.
pub const NOISE_CORE: f32 = 0.35;
/// Wavelengths (m) and weights of the noise octaves.
const OCTAVES: [(f32, f32); 3] = [(96.0, 1.0), (48.0, 0.5), (24.0, 0.25)];

/// Half edge (in cells) of the smoothing window for a brush of `radius` m.
pub fn smooth_kernel(radius: f32, cell: f32) -> i32 {
    ((radius / cell) / 3.0).round().clamp(1.0, 12.0) as i32
}

/// Smooths toward the box average whose size grows with the radius.
/// Uses a summed-area table, so the cost does not depend on the kernel size.
pub fn smooth(h: &mut [f32], f: &Field, locked: &[u8], p: (f32, f32), radius: f32, strength: f32) {
    let b = f.box_around(p, radius);
    if b.is_empty() || !f.fits(h.len()) {
        return;
    }
    let k = smooth_kernel(radius, f.cell);
    let r = CellBox {
        x0: (b.x0 - k).max(0),
        x1: (b.x1 + k).min(f.cols),
        z0: (b.z0 - k).max(0),
        z1: (b.z1 + k).min(f.rows),
    };
    let w = (r.x1 - r.x0) as usize + 1;
    let mut sat = vec![0f64; w * ((r.z1 - r.z0) as usize + 1)];
    for iz in r.z0..r.z1 {
        let row = (iz - r.z0) as usize + 1;
        let mut acc = 0f64;
        for ix in r.x0..r.x1 {
            let col = (ix - r.x0) as usize + 1;
            acc += f64::from(h[f.idx(ix, iz)]);
            sat[row * w + col] = sat[(row - 1) * w + col] + acc;
        }
    }
    let area = |x0: i32, z0: i32, x1: i32, z1: i32| -> f64 {
        let (a, c) = ((x0 - r.x0) as usize, (x1 - r.x0) as usize);
        let (b, d) = ((z0 - r.z0) as usize, (z1 - r.z0) as usize);
        sat[d * w + c] - sat[b * w + c] - sat[d * w + a] + sat[b * w + a]
    };
    for iz in b.z0..b.z1 {
        for ix in b.x0..b.x1 {
            let wgt = falloff(dist(f.center(ix, iz), p), radius, 0.0);
            let i = f.idx(ix, iz);
            if wgt <= 0.0 || !free(locked, i) {
                continue;
            }
            let (x0, x1) = ((ix - k).max(r.x0), (ix + k + 1).min(r.x1));
            let (z0, z1) = ((iz - k).max(r.z0), (iz + k + 1).min(r.z1));
            let n = f64::from((x1 - x0) * (z1 - z0));
            let avg = (area(x0, z0, x1, z1) / n) as f32;
            h[i] = f.clamp(lerp(h[i], avg, (wgt * strength).clamp(0.0, 1.0)));
        }
    }
}

/// Even slope from `a` (height `ha`) to `b` (height `hb`) in a band of half width `half`.
#[allow(clippy::too_many_arguments)]
pub fn slope(
    h: &mut [f32],
    f: &Field,
    locked: &[u8],
    a: (f32, f32),
    b: (f32, f32),
    ha: f32,
    hb: f32,
    half: f32,
    strength: f32,
) -> CellBox {
    let cb = f.box_of(
        a.0.min(b.0) - half,
        a.1.min(b.1) - half,
        a.0.max(b.0) + half,
        a.1.max(b.1) + half,
    );
    if cb.is_empty() || !f.fits(h.len()) || half <= 0.0 {
        return cb;
    }
    let (dx, dz) = (b.0 - a.0, b.1 - a.1);
    let len2 = dx * dx + dz * dz;
    for iz in cb.z0..cb.z1 {
        for ix in cb.x0..cb.x1 {
            let c = f.center(ix, iz);
            let t = if len2 < 1e-6 {
                0.0
            } else {
                (((c.0 - a.0) * dx + (c.1 - a.1) * dz) / len2).clamp(0.0, 1.0)
            };
            let wgt = falloff(dist(c, (a.0 + dx * t, a.1 + dz * t)), half, SLOPE_CORE);
            let i = f.idx(ix, iz);
            if wgt > 0.0 && free(locked, i) {
                let goal = lerp(ha, hb, t);
                h[i] = f.clamp(lerp(h[i], goal, (wgt * strength).clamp(0.0, 1.0)));
            }
        }
    }
    cb
}

/// Lifts toward `target` but never lowers; the edge stays soft (goal from the stroke start `base`).
#[allow(clippy::too_many_arguments)]
pub fn plateau(
    h: &mut [f32],
    base: &[f32],
    f: &Field,
    locked: &[u8],
    p: (f32, f32),
    radius: f32,
    target: f32,
    rate: f32,
) {
    let b = f.box_around(p, radius);
    if b.is_empty() || !f.fits(h.len()) || base.len() < f.len() {
        return;
    }
    for iz in b.z0..b.z1 {
        for ix in b.x0..b.x1 {
            let wgt = falloff(dist(f.center(ix, iz), p), radius, PLATEAU_CORE);
            let i = f.idx(ix, iz);
            if wgt <= 0.0 || !free(locked, i) || base[i] >= target {
                continue;
            }
            let goal = lerp(base[i], target, wgt);
            if h[i] < goal {
                h[i] = f.clamp(lerp(h[i], goal, rate.clamp(0.0, 1.0)).min(target));
            }
        }
    }
}

/// Natural unevenness: blends toward `base + amp * fbm`. Fixed `seed` per stroke, so painting
/// the same spot again in one stroke does not stack.
#[allow(clippy::too_many_arguments)]
pub fn noise(
    h: &mut [f32],
    base: &[f32],
    f: &Field,
    locked: &[u8],
    p: (f32, f32),
    radius: f32,
    amp: f32,
    seed: u32,
    rate: f32,
) {
    let b = f.box_around(p, radius);
    if b.is_empty() || !f.fits(h.len()) || base.len() < f.len() {
        return;
    }
    for iz in b.z0..b.z1 {
        for ix in b.x0..b.x1 {
            let c = f.center(ix, iz);
            let wgt = falloff(dist(c, p), radius, NOISE_CORE);
            let i = f.idx(ix, iz);
            if wgt <= 0.0 || !free(locked, i) {
                continue;
            }
            let goal = amp * fbm(c.0, c.1, seed) * wgt;
            let cur = h[i] - base[i];
            if goal.abs() > cur.abs() || goal * cur < 0.0 {
                h[i] = f.clamp(base[i] + lerp(cur, goal, rate.clamp(0.0, 1.0)));
            }
        }
    }
}

/// Fractal value noise in [-1, 1] at world (x, z).
pub fn fbm(x: f32, z: f32, seed: u32) -> f32 {
    let mut sum = 0.0;
    let mut norm = 0.0;
    for (o, (wave, weight)) in OCTAVES.iter().enumerate() {
        sum += value_noise(x / wave, z / wave, seed.wrapping_add(o as u32 * 7919)) * weight;
        norm += weight;
    }
    sum / norm
}

fn value_noise(x: f32, z: f32, seed: u32) -> f32 {
    let (ix, iz) = (x.floor() as i32, z.floor() as i32);
    let (fx, fz) = (x - ix as f32, z - iz as f32);
    let (sx, sz) = (fx * fx * (3.0 - 2.0 * fx), fz * fz * (3.0 - 2.0 * fz));
    let a = lerp(hash(ix, iz, seed), hash(ix + 1, iz, seed), sx);
    let b = lerp(hash(ix, iz + 1, seed), hash(ix + 1, iz + 1, seed), sx);
    lerp(a, b, sz)
}

/// Deterministic value in [-1, 1] for lattice point (x, z).
pub fn hash(x: i32, z: i32, seed: u32) -> f32 {
    let mut v = (x as u32).wrapping_mul(0x9E37_79B1)
        ^ (z as u32).wrapping_mul(0x85EB_CA77)
        ^ seed.wrapping_mul(0xC2B2_AE3D);
    v ^= v >> 15;
    v = v.wrapping_mul(0x2C1B_3C6D);
    v ^= v >> 12;
    v = v.wrapping_mul(0x297A_2D39);
    v ^= v >> 15;
    (v as f32 / u32::MAX as f32) * 2.0 - 1.0
}
