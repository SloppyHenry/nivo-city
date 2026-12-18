//! Erosion brush: water droplets carve channels and leave fans of debris in hollows
//! (hydraulic), then steep steps slump down to the angle of repose (thermal).
//!
//! Mass is kept: every meter a droplet removes is carried as sediment and put down
//! again inside the circle, and slumping moves material between neighbors in pairs.
//! Cuts and fills fade out towards [`MAX_CHANGE`] relative to the stroke start, so
//! holding the brush settles instead of digging deeper and deeper.

use super::grid::{Field, bilinear, dist, falloff, free};

const INERTIA: f32 = 0.3;
const CAPACITY: f32 = 2.0;
const MIN_SLOPE: f32 = 0.02;
const ERODE: f32 = 0.15;
const DEPOSIT: f32 = 0.1;
const EVAPORATE: f32 = 0.04;
const GRAVITY: f32 = 4.0;
const MAX_SPEED: f32 = 4.0;
const LIFETIME: usize = 30;
/// Largest cut or fill (m) against the stroke start; the effect fades towards it.
pub const MAX_CHANGE: f32 = 3.0;
/// Highest stable height step per meter of distance (about 31 degrees).
const TALUS: f32 = 0.6;
const SLUMP: f32 = 0.25;
/// How fast carved detail (the change against the stroke start) spreads out per stamp.
const SOFTEN: f32 = 0.6;
/// Radius (cells) of the patch a droplet digs from, so no single cell drops alone.
const DIG_RADIUS: f32 = 1.5;

/// Small deterministic random generator (xorshift32).
pub(crate) struct Rng(u32);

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

/// Brush circle (or the whole map) with lock mask and start heights: how much a cell may
/// change. `map` = whole map: weight 1 on every free cell, droplets never stop at a rim.
pub(crate) struct Area<'a> {
    pub f: Field,
    pub locked: &'a [u8],
    pub base: &'a [f32],
    pub p: (f32, f32),
    pub radius: f32,
    pub max_change: f32,
    pub lifetime: usize,
    pub map: bool,
}

impl Area<'_> {
    fn weight(&self, ix: i32, iz: i32) -> f32 {
        if ix < 0 || iz < 0 || ix >= self.f.cols || iz >= self.f.rows {
            return 0.0;
        }
        if !free(self.locked, self.f.idx(ix, iz)) {
            return 0.0;
        }
        if self.map {
            return 1.0;
        }
        falloff(dist(self.f.center(ix, iz), self.p), self.radius, 0.3)
    }

    /// Meters a cell may still move in direction `dir` (-1 cut, +1 fill). The limit
    /// shrinks with the circle weight `w`, so the edge tapers off smoothly.
    fn room(&self, h: &[f32], i: usize, dir: f32, w: f32) -> f32 {
        (self.max_change * w - (h[i] - self.base[i]) * dir).max(0.0)
    }

    /// Changes the cells around (u, v) by up to `amount` m in total (negative digs),
    /// scaled by circle weight and capped by the room left. Returns the change made.
    fn apply(
        &self,
        h: &mut [f32],
        u: f32,
        v: f32,
        amount: f32,
        dug: &mut Vec<(usize, f32)>,
    ) -> f32 {
        let (cx, cz) = (u.round() as i32, v.round() as i32);
        let mut cells = [(0usize, 0.0f32, 0.0f32); 9];
        let (mut n, mut total) = (0, 0.0f32);
        for dz in -1..=1 {
            for dx in -1..=1 {
                let (ix, iz) = (cx + dx, cz + dz);
                let d = ((ix as f32 - u).powi(2) + (iz as f32 - v).powi(2)).sqrt();
                let k = (DIG_RADIUS - d).max(0.0);
                let w = self.weight(ix, iz);
                total += k;
                if k * w > 0.0 {
                    let i = self.f.idx(ix, iz);
                    cells[n] = (i, k * w, self.room(h, i, amount.signum(), w));
                    n += 1;
                }
            }
        }
        let mut done = 0.0;
        for &(i, share, room) in &cells[..n] {
            let old = h[i];
            let step = (amount.abs() * share / total).min(room);
            h[i] = self.f.clamp(old + step * amount.signum());
            done += h[i] - old;
            if h[i] < old {
                dug.push((i, old - h[i]));
            }
        }
        done
    }
}

/// Number of droplets per stamp for a brush of `radius` m.
pub fn droplets(radius: f32, cell: f32, strength: f32) -> usize {
    let cells = (radius / cell).powi(2);
    (cells * 1.5 * strength.clamp(0.1, 4.0)).clamp(4.0, 900.0) as usize
}

/// One erosion stamp at `p`; `base` holds the stroke-start heights (may be empty).
#[allow(clippy::too_many_arguments)]
pub fn erode(
    h: &mut [f32],
    base: &[f32],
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
    // Without a stroke start the heights before this stamp are the reference.
    let before;
    let base = if base.len() == h.len() {
        base
    } else {
        before = h.to_vec();
        &before
    };
    let area = Area {
        f: *f,
        locked,
        base,
        p,
        radius,
        max_change: MAX_CHANGE,
        lifetime: LIFETIME,
        map: false,
    };
    let mut rng = Rng::new(seed);
    let mut dug = Vec::with_capacity(LIFETIME * 9);
    for _ in 0..droplets(radius, f.cell, strength) {
        let a = rng.next() * std::f32::consts::TAU;
        let r = radius * 0.85 * rng.next().sqrt();
        let (x, z) = (p.0 + a.cos() * r, p.1 + a.sin() * r);
        dug.clear();
        let left = droplet(
            h,
            &area,
            (x - f.ox) / f.cell - 0.5,
            (z - f.oz) / f.cell - 0.5,
            &mut dug,
        );
        refund(h, &dug, left);
    }
    thermal(h, &area, strength, SOFTEN);
}

/// Sediment a droplet still carries at its end goes back to where it was dug, in
/// proportion, so the stamp only moves material inside the circle.
pub(crate) fn refund(h: &mut [f32], dug: &[(usize, f32)], left: f32) {
    let total: f32 = dug.iter().map(|d| d.1).sum();
    if total <= 0.0 || left <= 0.0 {
        return;
    }
    let part = (left / total).min(1.0);
    for &(i, amount) in dug {
        h[i] += amount * part;
    }
}

/// Runs one droplet, noting dug cells in `dug`; returns the sediment left at the end.
pub(crate) fn droplet(
    h: &mut [f32],
    area: &Area,
    mut u: f32,
    mut v: f32,
    dug: &mut Vec<(usize, f32)>,
) -> f32 {
    let f = &area.f;
    let (mut du, mut dv, mut speed, mut water, mut sediment) =
        (0.0f32, 0.0f32, 1.0f32, 1.0f32, 0.0f32);
    for _ in 0..area.lifetime {
        let (here, gx, gz) = bilinear(f, h, u, v);
        du = du * INERTIA - gx * (1.0 - INERTIA);
        dv = dv * INERTIA - gz * (1.0 - INERTIA);
        let len = (du * du + dv * dv).sqrt();
        if len < 1e-6 {
            break;
        }
        let (nu, nv) = (u + du / len, v + dv / len);
        let world = (f.ox + (nu + 0.5) * f.cell, f.oz + (nv + 0.5) * f.cell);
        let inside = nu >= 0.0 && nv >= 0.0 && nu <= (f.cols - 1) as f32;
        let outside = !area.map && dist(world, area.p) > area.radius * 0.8;
        if !inside || nv > (f.rows - 1) as f32 || outside {
            break;
        }
        let dh = bilinear(f, h, nu, nv).0 - here;
        // Water slows towards the rim, so the debris fan settles inside the circle.
        let calm = if area.map {
            1.0
        } else {
            falloff(dist(world, area.p), area.radius, 0.3)
        };
        let cap = (-dh).max(MIN_SLOPE) * speed * water * CAPACITY * calm;
        if sediment > cap || dh > 0.0 {
            let want = if dh > 0.0 {
                dh.min(sediment)
            } else {
                (sediment - cap) * DEPOSIT
            };
            sediment -= area.apply(h, u, v, want, dug);
        } else {
            let want = ((cap - sediment) * ERODE).min(-dh * 0.5);
            sediment -= area.apply(h, u, v, -want, dug);
        }
        speed = (speed * speed + (-dh) * GRAVITY)
            .max(0.0)
            .sqrt()
            .min(MAX_SPEED);
        water *= 1.0 - EVAPORATE;
        u = nu;
        v = nv;
    }
    sediment - area.apply(h, u, v, sediment, dug)
}

/// Moves material between neighbors in pairs: down steps steeper than [`TALUS`], and
/// along the change against the stroke start so channels stay wide and soft.
pub(crate) fn thermal(h: &mut [f32], area: &Area, strength: f32, soften: f32) {
    let f = &area.f;
    let b = if area.map {
        f.box_of(
            f.ox,
            f.oz,
            f.ox + f.cols as f32 * f.cell,
            f.oz + f.rows as f32 * f.cell,
        )
    } else {
        f.box_around(area.p, area.radius)
    };
    let src = h.to_vec();
    let max_step = TALUS * f.cell;
    let rate = (SLUMP * strength).clamp(0.0, 0.5);
    let soften = (soften * strength).clamp(0.0, 0.2);
    for iz in b.z0..b.z1 {
        for ix in b.x0..b.x1 {
            let wi = area.weight(ix, iz);
            if wi <= 0.0 {
                continue;
            }
            for (nx, nz) in [(ix + 1, iz), (ix, iz + 1)] {
                let w = wi.min(area.weight(nx, nz));
                if w <= 0.0 {
                    continue;
                }
                let (i, j) = (f.idx(ix, iz), f.idx(nx, nz));
                let diff = src[i] - src[j];
                let excess = (diff.abs() - max_step).max(0.0);
                let carved = (src[i] - area.base[i]) - (src[j] - area.base[j]);
                let moved = excess * 0.25 * rate * diff.signum() * w + carved * soften * w;
                h[i] -= moved;
                h[j] += moved;
            }
        }
    }
}
