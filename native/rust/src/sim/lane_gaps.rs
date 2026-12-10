//! Gap to the car ahead along the lane network (counterpart: `LaneGaps.apply` in
//! `src/world/traffic/lanes/lane_gaps.gd`). The look-ahead cone in `car_gaps` misses a
//! leader around curves and at piece changes; along the route the queue is always seen.

use std::collections::HashMap;

use super::driver::{CAR_LENGTH, Driver, LEAD_RANGE};
use super::lanes::LaneNet;

/// Lowers `gaps[i]` to the bumper gap to the next car on the same piece, at the start of
/// the next piece, or ahead of it at a merge (zipper: the car closer to the merge goes
/// first). Of two cars at the same spot the one with the higher index waits.
pub fn apply(drivers: &[Driver], net: &LaneNet, gaps: &mut [f32]) {
    let mut on: HashMap<i32, Vec<(f64, usize)>> = HashMap::new();
    let mut into: HashMap<i32, Vec<(f64, usize)>> = HashMap::new();
    for (j, d) in drivers.iter().enumerate() {
        on.entry(d.piece).or_default().push((d.s, j));
        if d.next_piece >= 0 {
            let rest = net.pieces[d.piece as usize].length as f64 - d.s;
            into.entry(d.next_piece).or_default().push((rest, j));
        }
    }
    for (i, d) in drivers.iter().enumerate() {
        let mut best = f64::INFINITY;
        for &(s, j) in on.get(&d.piece).into_iter().flatten() {
            if j != i && (s > d.s || (s == d.s && j < i)) {
                best = best.min(s - d.s);
            }
        }
        if d.next_piece >= 0 && d.next_piece != d.piece {
            let rest = net.pieces[d.piece as usize].length as f64 - d.s;
            for &(s, _) in on.get(&d.next_piece).into_iter().flatten() {
                best = best.min(rest + s);
            }
            if rest < LEAD_RANGE {
                for &(r, j) in into.get(&d.next_piece).into_iter().flatten() {
                    let other = drivers[j].piece;
                    if other != d.piece && (r < rest || (r == rest && j < i)) {
                        best = best.min(rest - r);
                    }
                }
            }
        }
        if best < f64::INFINITY {
            gaps[i] = gaps[i].min((best - CAR_LENGTH) as f32);
        }
    }
}
