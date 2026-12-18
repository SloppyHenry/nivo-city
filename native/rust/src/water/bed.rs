//! River bed cross-section: a smooth U below the water level, banks that rise to the
//! natural ground. Computed from the line for any point, so the fine terrain mesh gets
//! smooth banks independent of the 8 m cells.

use super::grid::{lerp, smoothstep};
use super::river::RiverPoint;

/// Cut slope of the bank (height per m) and the minimum levee slope.
const CUT: f32 = 0.6;
const LEVEE: f32 = 0.25;
/// Highest levee above the water level in m (only where the ground lies lower).
const LEVEE_TOP: f32 = 0.5;
/// Narrowest bank zone in m.
const MIN_BANK: f32 = 4.0;

/// Width of the bank zone beside the water of half-width `half`.
pub fn bank(half: f32) -> f32 {
    half.max(MIN_BANK)
}

/// Ground height at distance `d` from the river center, `nat` = natural ground.
pub fn profile(nat: f32, d: f32, half: f32, depth: f32, level: f32) -> f32 {
    if d <= half {
        let s = d / half.max(1e-3);
        return level - depth * (1.0 - s * s);
    }
    let e = d - half;
    let b = bank(half);
    if e >= b {
        return nat;
    }
    let lo = (level + e * LEVEE)
        .min(level + LEVEE_TOP)
        .min(level + e * CUT);
    let target = nat.clamp(lo, level + e * CUT);
    lerp(target, nat, smoothstep(e / b))
}

/// Nearest point of a river: distance, and width/depth/level interpolated there.
pub struct Near {
    pub d: f32,
    pub half: f32,
    pub depth: f32,
    pub level: f32,
}

/// Nearest place on the river `r` to (x, z); None for fewer than two points.
pub fn nearest(r: &[RiverPoint], x: f32, z: f32) -> Option<Near> {
    let mut best: Option<Near> = None;
    for w in r.windows(2) {
        let (a, b) = (w[0], w[1]);
        let (dx, dz) = (b.x - a.x, b.z - a.z);
        let l2 = (dx * dx + dz * dz).max(1e-9);
        let t = (((x - a.x) * dx + (z - a.z) * dz) / l2).clamp(0.0, 1.0);
        let (px, pz) = (a.x + dx * t, a.z + dz * t);
        let d = ((x - px).powi(2) + (z - pz).powi(2)).sqrt();
        if best.as_ref().is_none_or(|n| d < n.d) {
            best = Some(Near {
                d,
                half: lerp(a.width, b.width, t) * 0.5,
                depth: lerp(a.depth, b.depth, t),
                level: lerp(a.level, b.level, t),
            });
        }
    }
    best
}

/// Carves all `rivers` into the grid `hs` (`w * w` values, point (j, k) at
/// `start + (j, k) * step`). The river with the smallest relative distance wins.
pub fn carve(rivers: &[Vec<RiverPoint>], hs: &mut [f32], w: usize, start: (f32, f32), step: f32) {
    let lo = (start.0 - step, start.1 - step);
    let hi = (start.0 + step * w as f32, start.1 + step * w as f32);
    let near: Vec<&Vec<RiverPoint>> = rivers.iter().filter(|r| touches(r, lo, hi)).collect();
    if near.is_empty() {
        return;
    }
    for k in 0..w {
        for j in 0..w {
            let (x, z) = (start.0 + j as f32 * step, start.1 + k as f32 * step);
            let i = k * w + j;
            let mut best = f32::INFINITY;
            let mut h = hs[i];
            for r in &near {
                if let Some(n) = nearest(r, x, z) {
                    let rel = n.d / (n.half + bank(n.half));
                    if rel < 1.0 && rel < best {
                        best = rel;
                        h = profile(hs[i], n.d, n.half, n.depth, n.level);
                    }
                }
            }
            hs[i] = h;
        }
    }
}

/// true if the river (with banks) reaches into the box lo..hi.
pub fn touches(r: &[RiverPoint], lo: (f32, f32), hi: (f32, f32)) -> bool {
    r.iter().any(|p| {
        let m = p.width * 0.5 + bank(p.width * 0.5) + 8.0;
        p.x + m >= lo.0 && p.x - m <= hi.0 && p.z + m >= lo.1 && p.z - m <= hi.1
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn profile_is_smooth_u_with_banks() {
        let (half, depth, level, nat) = (6.0, 2.0, 10.0, 11.0);
        assert!(
            (profile(nat, 0.0, half, depth, level) - 8.0).abs() < 1e-5,
            "sole"
        );
        assert!(
            (profile(nat, half, half, depth, level) - level).abs() < 1e-5,
            "shoreline"
        );
        let mut prev = profile(nat, 0.0, half, depth, level);
        for i in 1..=200 {
            let d = i as f32 * 0.1;
            let h = profile(nat, d, half, depth, level);
            assert!(h >= prev - 1e-4, "rises from the sole to the bank");
            assert!((h - prev).abs() < 0.2, "no step at {d}");
            prev = h;
        }
        assert_eq!(
            profile(nat, 30.0, half, depth, level),
            nat,
            "untouched outside"
        );
    }

    #[test]
    fn deep_valley_is_not_dug_to_sea() {
        // High ground (50 m): the bed stays near the level, not at sea height.
        let h = profile(50.5, 0.0, 5.0, 1.5, 50.0);
        assert!((h - 48.5).abs() < 1e-4);
    }

    #[test]
    fn carve_grid_touches_only_near_cells() {
        let r = vec![
            RiverPoint {
                x: 0.0,
                z: 20.0,
                width: 10.0,
                depth: 2.0,
                level: 3.0,
            },
            RiverPoint {
                x: 80.0,
                z: 20.0,
                width: 10.0,
                depth: 2.0,
                level: 2.0,
            },
        ];
        let w = 21;
        let mut hs = vec![4.0; w * w];
        carve(&[r], &mut hs, w, (0.0, 0.0), 2.0);
        assert!(hs[10 * w + 10] < 1.5, "center carved");
        assert_eq!(hs[w - 1], 4.0, "far bank untouched");
        assert_eq!(hs[20 * w], 4.0, "40 m away untouched");
    }
}
