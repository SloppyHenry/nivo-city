//! Seeded value noise for the generator: fractal (fbm) and ridged (sharp crests).

use crate::terrain_tools::kernels::hash;

fn value(x: f32, z: f32, seed: u32) -> f32 {
    let (ix, iz) = (x.floor() as i32, z.floor() as i32);
    let (fx, fz) = (x - ix as f32, z - iz as f32);
    let (sx, sz) = (fx * fx * (3.0 - 2.0 * fx), fz * fz * (3.0 - 2.0 * fz));
    let a = hash(ix, iz, seed) + (hash(ix + 1, iz, seed) - hash(ix, iz, seed)) * sx;
    let b = hash(ix, iz + 1, seed) + (hash(ix + 1, iz + 1, seed) - hash(ix, iz + 1, seed)) * sx;
    a + (b - a) * sz
}

/// Fractal noise in about [-1, 1]; `wave` = largest wavelength in m.
pub fn fbm(x: f32, z: f32, seed: u32, wave: f32, octaves: u32) -> f32 {
    let (mut sum, mut norm, mut amp, mut w) = (0.0, 0.0, 1.0, wave);
    for o in 0..octaves {
        // Each octave turned a little, so the lattice does not show.
        let (rx, rz) = (x * 0.8 - z * 0.6, x * 0.6 + z * 0.8);
        let (px, pz) = if o % 2 == 0 { (x, z) } else { (rx, rz) };
        sum += value(px / w, pz / w, seed.wrapping_add(o * 7919)) * amp;
        norm += amp;
        amp *= 0.5;
        w *= 0.5;
    }
    sum / norm
}

/// Ridged multifractal in [0, 1]: sharp crests where the noise crosses zero, finer crests
/// only on the higher ground (weight feedback), so mountains get ridges and gullies.
pub fn ridged(x: f32, z: f32, seed: u32, wave: f32, octaves: u32) -> f32 {
    let (mut sum, mut norm, mut amp, mut w, mut weight) = (0.0, 0.0, 1.0, wave, 1.0f32);
    for o in 0..octaves {
        let n = value(x / w, z / w, seed.wrapping_add(o * 104_729));
        let r = (1.0 - n.abs()).powi(2) * weight;
        sum += r * amp;
        norm += amp;
        weight = (r * 1.6).clamp(0.0, 1.0);
        amp *= 0.5;
        w *= 0.5;
    }
    sum / norm
}

/// Deterministic value in [0, 1) for an integer and the seed.
pub fn unit(i: i32, seed: u32) -> f32 {
    (hash(i, 7, seed) + 1.0) * 0.5
}
