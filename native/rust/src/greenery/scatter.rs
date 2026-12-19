//! Growth brush: scatters forest, meadow, bushes, rock and reed over an area by rules of
//! height, slope, distance to water and blocked ground (streets, houses, zones). Candidates sit
//! on a jittered grid fixed in the world (same place → same spots), so painting twice over the
//! same ground adds nothing new and the result does not depend on the stroke.

use crate::water::grid::Grid;

/// Kinds in the order of the brush mix.
#[cfg_attr(not(test), allow(dead_code))]
pub const FOREST: usize = 0;
#[cfg_attr(not(test), allow(dead_code))]
pub const MEADOW: usize = 1;
#[cfg_attr(not(test), allow(dead_code))]
pub const BUSH: usize = 2;
#[cfg_attr(not(test), allow(dead_code))]
pub const ROCK: usize = 3;
#[cfg_attr(not(test), allow(dead_code))]
pub const REED: usize = 4;
pub const KINDS: usize = 5;
/// Sea level (no plant below it).
const SEA: f32 = -0.4;
/// Reed may stand this far out in the water (m from the shore), where it is still shallow.
pub const REED_WADE: f32 = 1.0;

/// Where one kind may grow: slope range (height per m), least and most distance to water (m).
#[derive(Clone, Copy, Debug)]
pub struct Rule {
    pub slope: (f32, f32),
    pub water: (f32, f32),
}

/// The rules of the five kinds: reed only at the shore, rock only from a slope on, trees and
/// bushes off the water's edge.
pub const RULES: [Rule; KINDS] = [
    Rule {
        slope: (0.0, 0.6),
        water: (6.0, f32::INFINITY),
    },
    Rule {
        slope: (0.0, 0.35),
        water: (3.0, f32::INFINITY),
    },
    Rule {
        slope: (0.0, 0.7),
        water: (3.0, f32::INFINITY),
    },
    Rule {
        slope: (0.45, f32::INFINITY),
        water: (2.0, f32::INFINITY),
    },
    Rule {
        slope: (0.0, 0.3),
        water: (0.0, 8.0),
    },
];

/// What the scatter needs to know about the ground besides the heights.
pub struct Ground<'a> {
    pub grid: Grid<'a>,
    /// Distance to water in m (`Fn(x, z)`), 0 in the water.
    pub water: &'a dyn Fn(f32, f32) -> f32,
    /// true where nothing may grow (street, house, zone).
    pub blocked: &'a dyn Fn(f32, f32) -> bool,
}

/// Area to fill: circle (center, radius) or rectangle (min, max).
#[derive(Clone, Copy, Debug)]
pub enum Area {
    Circle((f32, f32), f32),
    Rect((f32, f32), (f32, f32)),
}

impl Area {
    fn bounds(&self) -> ((f32, f32), (f32, f32)) {
        match *self {
            Area::Circle(c, r) => ((c.0 - r, c.1 - r), (c.0 + r, c.1 + r)),
            Area::Rect(a, b) => (a, b),
        }
    }

    fn has(&self, x: f32, z: f32) -> bool {
        match *self {
            Area::Circle(c, r) => (x - c.0).powi(2) + (z - c.1).powi(2) <= r * r,
            Area::Rect(a, b) => x >= a.0 && x <= b.0 && z >= a.1 && z <= b.1,
        }
    }
}

/// Slope (height per m) at (x, z).
pub fn slope(g: &Grid, x: f32, z: f32) -> f32 {
    let e = g.cell * 0.5;
    let dx = g.height_at(x + e, z) - g.height_at(x - e, z);
    let dz = g.height_at(x, z + e) - g.height_at(x, z - e);
    (dx * dx + dz * dz).sqrt() / (2.0 * e)
}

/// Kinds that may grow at (x, z), as a mask over [`KINDS`].
pub fn allowed(g: &Ground, x: f32, z: f32) -> [bool; KINDS] {
    let mut out = [false; KINDS];
    if g.grid.height_at(x, z) < SEA + 0.6 || (g.blocked)(x, z) {
        return out;
    }
    let s = slope(&g.grid, x, z);
    let w = (g.water)(x, z);
    for (k, r) in RULES.iter().enumerate() {
        out[k] = s >= r.slope.0 && s <= r.slope.1 && w >= r.water.0 && w <= r.water.1;
    }
    if w <= 0.0 {
        // In the water only reed, and only right at the shore.
        out = [false; KINDS];
        out[REED] = s <= RULES[REED].slope.1 && shore_near(g, x, z);
    }
    out
}

/// true if land lies within [`REED_WADE`] of (x, z).
fn shore_near(g: &Ground, x: f32, z: f32) -> bool {
    let d = REED_WADE;
    [(d, 0.0), (-d, 0.0), (0.0, d), (0.0, -d)]
        .iter()
        .any(|&(dx, dz)| (g.water)(x + dx, z + dz) > 0.0)
}

/// Plants in `area` at `density` per 100 m² with the kind weights `mix`: (x, z, kind).
pub fn scatter(
    g: &Ground,
    area: Area,
    density: f32,
    mix: &[f32; KINDS],
    seed: u32,
) -> Vec<(f32, f32, usize)> {
    let mut out = Vec::new();
    if density <= 0.0 || mix.iter().all(|&m| m <= 0.0) {
        return out;
    }
    let gap = (100.0 / density).sqrt();
    let (lo, hi) = area.bounds();
    let (i0, i1) = ((lo.0 / gap).floor() as i64, (hi.0 / gap).ceil() as i64);
    let (k0, k1) = ((lo.1 / gap).floor() as i64, (hi.1 / gap).ceil() as i64);
    for k in k0..=k1 {
        for i in i0..=i1 {
            let h = hash(i, k, seed);
            let x = (i as f32 + 0.15 + 0.7 * unit(h)) * gap;
            let z = (k as f32 + 0.15 + 0.7 * unit(h >> 11)) * gap;
            if !area.has(x, z) {
                continue;
            }
            if let Some(kind) = pick(&allowed(g, x, z), mix, unit(h >> 22)) {
                out.push((x, z, kind));
            }
        }
    }
    out
}

/// Kind by weight among the allowed ones; None if none is allowed.
fn pick(ok: &[bool; KINDS], mix: &[f32; KINDS], r: f32) -> Option<usize> {
    let total: f32 = (0..KINDS).filter(|&k| ok[k]).map(|k| mix[k].max(0.0)).sum();
    if total <= 0.0 {
        return None;
    }
    let mut t = r * total;
    for k in 0..KINDS {
        if ok[k] && mix[k] > 0.0 {
            if t < mix[k] {
                return Some(k);
            }
            t -= mix[k];
        }
    }
    (0..KINDS).rev().find(|&k| ok[k] && mix[k] > 0.0)
}

fn hash(i: i64, k: i64, seed: u32) -> u32 {
    let mut h = (i as u32).wrapping_mul(0x9E37_79B1) ^ (k as u32).wrapping_mul(0x85EB_CA77) ^ seed;
    h ^= h >> 15;
    h = h.wrapping_mul(0x2C1B_3C6D);
    h ^= h >> 12;
    h = h.wrapping_mul(0x297A_2D39);
    h ^ (h >> 15)
}

fn unit(h: u32) -> f32 {
    (h & 0x7FF) as f32 / 2048.0
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::water::grid::slope_grid;

    /// Lake in the west (x < 60), flat shore up to x = 160, steep cliff beyond.
    fn ground<'a>(
        h: &'a [f32],
        blocked: &'a dyn Fn(f32, f32) -> bool,
        water: &'a dyn Fn(f32, f32) -> f32,
    ) -> Ground<'a> {
        Ground {
            grid: Grid {
                heights: h,
                cols: 40,
                rows: 20,
                ox: 0.0,
                oz: 0.0,
                cell: 8.0,
            },
            water,
            blocked,
        }
    }

    fn heights() -> Vec<f32> {
        slope_grid(40, 20, |x, _| {
            if x < 160.0 {
                2.0
            } else {
                2.0 + (x - 160.0) * 0.8
            }
        })
    }

    #[test]
    fn rules_put_reed_at_the_shore_rock_on_the_cliff_trees_inland() {
        let h = heights();
        let water = |x: f32, _: f32| (x - 60.0).max(0.0);
        let free = |_: f32, _: f32| false;
        let g = ground(&h, &free, &water);
        let all = [1.0; KINDS];
        let p = scatter(&g, Area::Rect((0.0, 0.0), (300.0, 150.0)), 2.0, &all, 7);
        assert!(p.len() > 100);
        for &(x, _, k) in &p {
            if k == REED {
                assert!(x >= 59.0 - 1e-3, "reed at most a wade into the water: {x}");
                assert!(x <= 68.0 + 1e-3, "reed only at the shore: {x}");
            } else {
                assert!(x >= 60.5, "nothing else in the water at x = {x}");
            }
            if k == ROCK {
                assert!(x > 150.0, "rock only on the steep slope: {x}");
            }
            if k == FOREST {
                assert!(
                    (66.0..175.0).contains(&x),
                    "trees off the shore and not on the cliff: {x}"
                );
            }
        }
        for k in [FOREST, MEADOW, BUSH, ROCK, REED] {
            assert!(p.iter().any(|q| q.2 == k), "kind {k} grows somewhere");
        }
        assert!(
            p.iter().any(|q| q.2 == REED && q.0 < 60.0),
            "some reed stands in the shallow water"
        );
    }

    #[test]
    fn blocked_ground_stays_empty_and_spots_are_stable() {
        let h = heights();
        let water = |_: f32, _: f32| 100.0;
        let road = |_: f32, z: f32| (z - 80.0).abs() < 6.0;
        let g = ground(&h, &road, &water);
        let mix = [1.0, 0.0, 0.0, 0.0, 0.0];
        let a = scatter(&g, Area::Circle((100.0, 80.0), 40.0), 3.0, &mix, 1);
        assert!(
            a.iter().all(|q| (q.1 - 80.0).abs() >= 6.0),
            "no tree on the street"
        );
        assert!(a.iter().all(|q| q.2 == FOREST));
        let b = scatter(&g, Area::Circle((100.0, 80.0), 40.0), 3.0, &mix, 1);
        assert_eq!(a, b, "same ground, same spots");
        let wide = scatter(&g, Area::Circle((110.0, 80.0), 60.0), 3.0, &mix, 1);
        assert!(
            a.iter().all(|q| wide.contains(q)),
            "spots fixed in the world, not in the stroke"
        );
        let dense = scatter(&g, Area::Rect((0.0, 0.0), (100.0, 100.0)), 4.0, &mix, 1).len();
        let sparse = scatter(&g, Area::Rect((0.0, 0.0), (100.0, 100.0)), 1.0, &mix, 1).len();
        assert!(dense > sparse * 3, "density counts: {dense} vs {sparse}");
    }
}
