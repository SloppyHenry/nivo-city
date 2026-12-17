//! Erosion brush: water droplets carve channels and deposit in hollows (hydraulic),
//! then steep steps slump down to the angle of repose (thermal). Only cells in the
//! circle change (weighted by the falloff), locked cells stay.

use super::grid::{Field, bilinear, dist, falloff, free};

const INERTIA: f32 = 0.1;
const CAPACITY: f32 = 4.0;
const MIN_SLOPE: f32 = 0.05;
const ERODE: f32 = 0.3;
const DEPOSIT: f32 = 0.3;
const EVAPORATE: f32 = 0.03;
const GRAVITY: f32 = 4.0;
const LIFETIME: usize = 40;
/// Highest stable height step per meter of distance (about 35 degrees).
const TALUS: f32 = 0.7;
const SLUMP: f32 = 0.25;

/// Small deterministic random generator (xorshift32).
pub struct Rng(u32);

impl Rng {
    pub fn new(seed: u32) -> Self {
        Rng(seed.wrapping_mul(747_796_405).wrapping_add(2_891_336_453) | 1)
    }

    pub fn next(&mut self) -> f32 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 17;
        self.0 ^= self.0 << 5;
        self.0 as f32 / u32::MAX as f32
    }
}

/// Brush circle with lock mask: how much a cell may change.
struct Area<'a> {
    f: Field,
    locked: &'a [u8],
    p: (f32, f32),
    radius: f32,
}

impl Area<'_> {
    fn weight(&self, ix: i32, iz: i32) -> f32 {
        if ix < 0 || iz < 0 || ix >= self.f.cols || iz >= self.f.rows {
            return 0.0;
        }
        if !free(self.locked, self.f.idx(ix, iz)) {
            return 0.0;
        }
        falloff(dist(self.f.center(ix, iz), self.p), self.radius, 0.3)
    }

    /// Adds `amount` (m, may be negative) to the four cells around (u, v).
    fn spread(&self, h: &mut [f32], u: f32, v: f32, amount: f32) {
        let ix = (u.floor() as i32).clamp(0, self.f.cols - 2);
        let iz = (v.floor() as i32).clamp(0, self.f.rows - 2);
        let (fx, fz) = (u - ix as f32, v - iz as f32);
        let parts = [
            (0, 0, (1.0 - fx) * (1.0 - fz)),
            (1, 0, fx * (1.0 - fz)),
            (0, 1, (1.0 - fx) * fz),
            (1, 1, fx * fz),
        ];
        for (dx, dz, share) in parts {
            let w = self.weight(ix + dx, iz + dz);
            if w > 0.0 {
                let i = self.f.idx(ix + dx, iz + dz);
                h[i] = self.f.clamp(h[i] + amount * share * w);
            }
        }
    }
}

/// Number of droplets per stamp for a brush of `radius` m.
pub fn droplets(radius: f32, cell: f32, strength: f32) -> usize {
    let cells = (radius / cell).powi(2);
    (cells * 1.5 * strength.clamp(0.1, 4.0)).clamp(4.0, 900.0) as usize
}

/// One erosion stamp at `p`.
#[allow(clippy::too_many_arguments)]
pub fn erode(
    h: &mut [f32],
    f: &Field,
    locked: &[u8],
    p: (f32, f32),
    radius: f32,
    strength: f32,
    seed: u32,
) {
    if f.box_around(p, radius).is_empty() || !f.fits(h.len()) || radius <= 0.0 {
        return;
    }
    let area = Area {
        f: *f,
        locked,
        p,
        radius,
    };
    let mut rng = Rng::new(seed);
    for _ in 0..droplets(radius, f.cell, strength) {
        let a = rng.next() * std::f32::consts::TAU;
        let r = radius * rng.next().sqrt();
        let x = p.0 + a.cos() * r;
        let z = p.1 + a.sin() * r;
        droplet(
            h,
            &area,
            (x - f.ox) / f.cell - 0.5,
            (z - f.oz) / f.cell - 0.5,
        );
    }
    thermal(h, &area, strength);
}

fn droplet(h: &mut [f32], area: &Area, mut u: f32, mut v: f32) {
    let f = &area.f;
    let (mut du, mut dv, mut speed, mut water, mut sediment) =
        (0.0f32, 0.0f32, 1.0f32, 1.0f32, 0.0f32);
    for _ in 0..LIFETIME {
        let (here, gx, gz) = bilinear(f, h, u, v);
        du = du * INERTIA - gx * (1.0 - INERTIA);
        dv = dv * INERTIA - gz * (1.0 - INERTIA);
        let len = (du * du + dv * dv).sqrt();
        if len < 1e-6 {
            break;
        }
        du /= len;
        dv /= len;
        let (nu, nv) = (u + du, v + dv);
        let world = (f.ox + (nu + 0.5) * f.cell, f.oz + (nv + 0.5) * f.cell);
        if nu < 0.0 || nv < 0.0 || nu > (f.cols - 1) as f32 || nv > (f.rows - 1) as f32 {
            break;
        }
        if dist(world, area.p) > area.radius {
            break;
        }
        let dh = bilinear(f, h, nu, nv).0 - here;
        let cap = (-dh).max(MIN_SLOPE) * speed * water * CAPACITY;
        if sediment > cap || dh > 0.0 {
            let drop = if dh > 0.0 {
                dh.min(sediment)
            } else {
                (sediment - cap) * DEPOSIT
            };
            sediment -= drop;
            area.spread(h, u, v, drop);
        } else {
            let take = ((cap - sediment) * ERODE).min(-dh);
            sediment += take;
            area.spread(h, u, v, -take);
        }
        speed = (speed * speed + (-dh) * GRAVITY).max(0.0).sqrt();
        water *= 1.0 - EVAPORATE;
        u = nu;
        v = nv;
    }
}

/// Moves material from cells that are steeper than [`TALUS`] to their lower neighbors.
fn thermal(h: &mut [f32], area: &Area, strength: f32) {
    let f = &area.f;
    let b = f.box_around(area.p, area.radius);
    let src = h.to_vec();
    let max_step = TALUS * f.cell;
    let rate = (SLUMP * strength).clamp(0.0, 0.5);
    for iz in b.z0..b.z1 {
        for ix in b.x0..b.x1 {
            let w = area.weight(ix, iz);
            if w <= 0.0 {
                continue;
            }
            let i = f.idx(ix, iz);
            for (dx, dz) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let (nx, nz) = (ix + dx, iz + dz);
                if nx < 0 || nz < 0 || nx >= f.cols || nz >= f.rows {
                    continue;
                }
                let j = f.idx(nx, nz);
                let diff = src[i] - src[j];
                if diff.abs() <= max_step {
                    continue;
                }
                // Each cell only moves its own share; the neighbor does the same from its side.
                let moved = (diff.abs() - max_step) * 0.25 * rate * w * diff.signum();
                h[i] = f.clamp(h[i] - moved);
            }
        }
    }
}
