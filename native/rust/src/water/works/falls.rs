//! Waterfalls and rapids along a river: found where the water level drops by a step within a
//! short stretch, and set by hand (the level drops by a height at one point and stays there
//! until the river catches up, so it never rises).

use crate::water::river::RiverPoint;

/// Stretch over which a drop counts as one fall, in m.
pub const SPAN: f32 = 14.0;
/// Below this share of the step height a drop is a rapid, not a fall.
pub const RAPID_SHARE: f32 = 0.3;

/// One place: first and last point index, drop in m, true = fall (false = rapid).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Fall {
    pub from: usize,
    pub to: usize,
    pub drop: f32,
    pub fall: bool,
}

/// Falls (drop ≥ `step`) and rapids (drop ≥ `step` · [`RAPID_SHARE`]) of river `r`.
pub fn detect(r: &[RiverPoint], step: f32) -> Vec<Fall> {
    let mut out = Vec::new();
    let mut i = 0;
    while i + 1 < r.len() {
        let mut j = i + 1;
        let mut along = dist(&r[i], &r[j]);
        while j + 1 < r.len() && along + dist(&r[j], &r[j + 1]) <= SPAN {
            along += dist(&r[j], &r[j + 1]);
            j += 1;
        }
        let drop = r[i].level - r[j].level;
        if drop >= step * RAPID_SHARE && drop > 0.0 {
            out.push(Fall {
                from: i,
                to: j,
                drop,
                fall: drop >= step,
            });
            i = j;
        } else {
            i += 1;
        }
    }
    out
}

/// Sets a fall of `height` m at point `at`: the level after it drops at once and only
/// follows the river again where it is lower anyway.
pub fn set_fall(levels: &mut [f32], at: usize, height: f32) {
    if at + 1 >= levels.len() {
        return;
    }
    let below = levels[at] - height.max(0.0);
    for l in levels.iter_mut().skip(at + 1) {
        *l = l.min(below);
    }
}

fn dist(a: &RiverPoint, b: &RiverPoint) -> f32 {
    ((a.x - b.x).powi(2) + (a.z - b.z).powi(2)).sqrt()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn river(levels: &[f32]) -> Vec<RiverPoint> {
        levels
            .iter()
            .enumerate()
            .map(|(i, &l)| RiverPoint {
                x: i as f32 * 6.0,
                z: 0.0,
                width: 10.0,
                depth: 1.5,
                level: l,
            })
            .collect()
    }

    #[test]
    fn finds_falls_and_rapids_by_step_height() {
        let r = river(&[
            20.0, 20.0, 20.0, 14.0, 14.0, 14.0, 14.0, 13.0, 13.0, 13.0, 13.0,
        ]);
        let f = detect(&r, 3.0);
        assert_eq!(f.len(), 2, "{f:?}");
        assert!(f[0].fall && (f[0].drop - 6.0).abs() < 1e-4);
        assert!(
            !f[1].fall && (f[1].drop - 1.0).abs() < 1e-4,
            "1 m = rapid at 3 m step (from 0.9 m)"
        );
        assert!(
            detect(&r, 8.0).iter().all(|x| !x.fall),
            "higher threshold: no fall"
        );
    }

    #[test]
    fn set_fall_drops_at_once_and_stays_monotone() {
        let mut l = vec![10.0, 9.5, 9.0, 8.5, 8.0, 7.5, 2.0];
        set_fall(&mut l, 1, 3.0);
        assert_eq!(l, vec![10.0, 9.5, 6.5, 6.5, 6.5, 6.5, 2.0]);
        assert!(l.windows(2).all(|w| w[1] <= w[0]));
        assert!(!detect(&river(&l), 3.0).is_empty(), "the new fall is found");
    }
}
