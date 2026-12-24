//! Where the driver gets out: on dry land if some is in reach, else to the shallowest place
//! at the bank, otherwise into the water beside the hull; never into a wall and never onto ground too high to climb.

use super::{HALF, REACH, V2, world};
use crate::solid::grid::{Figure, Solids};
use crate::water::query::Scene;
use crate::water::swim::CLIMB;

/// Water up to here (m) still counts as land.
const WET_FEET: f32 = 0.5;
/// First step beside the hull (m).
const BESIDE: f32 = 0.6;

/// The place and whether it is land.
pub fn spot(water: &Scene, solids: Option<&Solids>, at: V2, yaw: f32, f: Figure) -> (V2, bool) {
    let level = water.sample(at[0], at[1]).level;
    let level = if level.is_nan() {
        water.sample(at[0], at[1]).bed
    } else {
        level
    };
    let open = |p: V2, y: f32| solids.is_none_or(|s| s.free(p, y, f, &[]) && s.open(p, y, f, &[]));
    let reaches = |from: V2, to: V2, y: f32| {
        solids.is_none_or(|s| {
            let q = s.walk(from, to, y, f, &[]);
            (q[0] - to[0]).hypot(q[1] - to[1]) < 0.2
        })
    };
    let mut shallow: Option<(V2, f32)> = None;
    let mut wet = None;
    for i in 0..=((REACH - BESIDE) / 0.35) as usize {
        let d = BESIDE + 0.35 * i as f32;
        for (dir, base) in around() {
            let p = world(at, yaw, [base[0] + dir[0] * d, base[1] + dir[1] * d]);
            let s = water.sample(p[0], p[1]);
            let from = world(at, yaw, [base[0] + dir[0] * 0.3, base[1] + dir[1] * 0.3]);
            if s.depth() < WET_FEET {
                let better = shallow.is_none_or(|(_, d)| s.depth() < d - 0.05);
                if better && s.bed - level <= CLIMB && open(p, s.bed) && reaches(from, p, s.bed) {
                    if s.depth() <= 0.0 {
                        return (p, true);
                    }
                    shallow = Some((p, s.depth()));
                }
            } else if wet.is_none() && (s.level - level).abs() < 0.5 && open(p, level - 1.0) {
                wet = Some(p);
            }
        }
    }
    match shallow {
        Some((p, _)) => (p, true),
        None => (wet.unwrap_or(at), false),
    }
}

/// Directions out of the hull with their starting points: beside the helm first.
fn around() -> impl Iterator<Item = (V2, V2)> {
    [0.0, -2.0, 2.0, -3.6, 3.4]
        .into_iter()
        .flat_map(|z| [[1.0, z], [-1.0, z]])
        .map(|[s, z]| ([s, 0.0], [s * HALF[0], z]))
        .chain([([0.0, 1.0], [0.0, HALF[1]]), ([0.0, -1.0], [0.0, -HALF[1]])])
}
