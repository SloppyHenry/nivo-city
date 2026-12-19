//! Soft border for players and cars: a warning first, then braking against the border, and
//! never past it. No invisible wall: speed along the border and away from it stays.

/// From this distance to the border (m) the warning grows.
pub const WARN: f32 = 90.0;
/// Inside this distance the movement towards the border is braked to zero at the border.
pub const SOFT: f32 = 35.0;

/// Rectangle of the playable map (x0, z0, x1, z1).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Area {
    pub x0: f32,
    pub z0: f32,
    pub x1: f32,
    pub z1: f32,
}

/// Outcome for one frame: velocity, position (pulled back inside) and warning 0..1.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Step {
    pub vel: (f32, f32),
    pub pos: (f32, f32),
    pub warn: f32,
}

/// Distance to the nearest border (negative outside) and its outward normal.
pub fn nearest(a: &Area, p: (f32, f32)) -> (f32, (f32, f32)) {
    let sides = [
        (p.0 - a.x0, (-1.0, 0.0)),
        (a.x1 - p.0, (1.0, 0.0)),
        (p.1 - a.z0, (0.0, -1.0)),
        (a.z1 - p.1, (0.0, 1.0)),
    ];
    sides
        .into_iter()
        .fold((f32::INFINITY, (0.0, 0.0)), |best, s| {
            if s.0 < best.0 { s } else { best }
        })
}

/// Applies the soft border to position `p` and velocity `v` (both in the xz plane).
pub fn step(a: &Area, p: (f32, f32), v: (f32, f32)) -> Step {
    let (d, n) = nearest(a, p);
    let warn = ((WARN - d) / (WARN - SOFT)).clamp(0.0, 1.0);
    let mut vel = v;
    let out = v.0 * n.0 + v.1 * n.1;
    if d < SOFT && out > 0.0 {
        let keep = (d / SOFT).clamp(0.0, 1.0);
        let cut = out * (1.0 - keep);
        vel = (v.0 - n.0 * cut, v.1 - n.1 * cut);
    }
    let push = (-d).max(0.0);
    let pos = (p.0 - n.0 * push, p.1 - n.1 * push);
    Step { vel, pos, warn }
}

/// Street ends near the border: `ends` are [x, z, dx, dz] per end (direction pointing out of
/// the street). Returns the ends whose ray leaves the map within `reach` meters, moved onto the
/// border: [x, z, dx, dz] with the unit direction.
pub fn exits(a: &Area, ends: &[f32], reach: f32) -> Vec<f32> {
    let mut out = Vec::new();
    for e in ends.as_chunks::<4>().0 {
        let (x, z) = (e[0], e[1]);
        let len = (e[2] * e[2] + e[3] * e[3]).sqrt();
        if len < 1e-6 {
            continue;
        }
        let (dx, dz) = (e[2] / len, e[3] / len);
        let t = ray_out(a, (x, z), (dx, dz));
        if t.is_finite() && t <= reach {
            out.extend_from_slice(&[x + dx * t, z + dz * t, dx, dz]);
        }
    }
    out
}

/// Length of the ray from `p` (inside) along unit `d` until it leaves the area.
fn ray_out(a: &Area, p: (f32, f32), d: (f32, f32)) -> f32 {
    let along = |pos: f32, dir: f32, lo: f32, hi: f32| {
        if dir > 1e-6 {
            (hi - pos) / dir
        } else if dir < -1e-6 {
            (lo - pos) / dir
        } else {
            f32::INFINITY
        }
    };
    along(p.0, d.0, a.x0, a.x1)
        .min(along(p.1, d.1, a.z0, a.z1))
        .max(0.0)
}
