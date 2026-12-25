//! Gap to the car ahead along the lane network (counterpart: `LaneGaps.apply` in
//! `src/world/traffic/lanes/lane_gaps.gd`). The look-ahead cone in `car_gaps` misses a
//! leader around curves and at piece changes; along the route the queue is always seen.

use std::collections::HashMap;

use super::driver::{Driver, LEAD_RANGE};
use super::lanes::LaneNet;
use crate::car_gaps::TWIN_RADIUS;

/// Lowers `gaps[i]` to the bumper gap to the next car on the same piece, at the start of
/// the next piece, or ahead of it at a merge (zipper: the car closer to the merge goes
/// first). Of two cars at the same spot the one with the higher index waits.
/// Wrecks (`wreck[j]`) lie off their lane and are seen only by the look-ahead cone.
pub fn apply(drivers: &[Driver], wreck: &[bool], net: &LaneNet, gaps: &mut [f32]) {
    for (g, lead) in gaps.iter_mut().zip(leaders(drivers, wreck, net)) {
        if let Some((gap, _)) = lead {
            *g = g.min(gap as f32);
        }
    }
}

/// Per car the bumper gap to the next car on its route and which one that is.
pub fn leaders(drivers: &[Driver], wreck: &[bool], net: &LaneNet) -> Vec<Option<(f64, usize)>> {
    let mut on: HashMap<i32, Vec<(f64, usize)>> = HashMap::new();
    let mut into: HashMap<i32, Vec<(f64, usize)>> = HashMap::new();
    for (j, d) in drivers.iter().enumerate() {
        if wreck.get(j).copied().unwrap_or(false) {
            continue;
        }
        on.entry(d.piece).or_default().push((d.s, j));
        if d.next_piece >= 0 {
            let rest = net.pieces[d.piece as usize].length as f64 - d.s;
            into.entry(d.next_piece).or_default().push((rest, j));
        }
    }
    let mut out = Vec::with_capacity(drivers.len());
    for (i, d) in drivers.iter().enumerate() {
        let mut best: Option<(f64, usize)> = None;
        let mut keep = |dist: f64, j: usize| {
            // A siren passes the cars that made way; their bodies are still seen by the cone.
            let o = &drivers[j];
            if (d.siren && o.aside > 0.0) || d.past.contains(&o.id) {
                return;
            }
            let gap = dist - half_sum(d, o);
            if best.is_none_or(|b| gap < b.0) {
                best = Some((gap, j));
            }
        };
        for &(s, j) in on.get(&d.piece).into_iter().flatten() {
            if j != i && (s > d.s || (s == d.s && j < i)) {
                keep(s - d.s, j);
            }
        }
        if d.next_piece >= 0 && d.next_piece != d.piece {
            let rest = net.pieces[d.piece as usize].length as f64 - d.s;
            for &(s, j) in on.get(&d.next_piece).into_iter().flatten() {
                keep(rest + s, j);
            }
            if rest < LEAD_RANGE {
                for &(r, j) in into.get(&d.next_piece).into_iter().flatten() {
                    let other = drivers[j].piece;
                    if other != d.piece && (r < rest || (r == rest && j < i)) {
                        keep(rest - r, j);
                    }
                }
            }
        }
        out.push(best);
    }
    out
}

/// Whether car `i` stands on top of car `j` but goes before it on the lane. Of two such cars
/// the look-ahead lets the one with the higher number wait ([`crate::car_gaps::TWIN_RADIUS`]);
/// if [`leaders`] lets the other one wait, neither would ever go on.
pub fn leads_twin(
    drivers: &[Driver],
    wreck: &[bool],
    net: &LaneNet,
    pos: &[[f32; 2]],
    i: usize,
    j: usize,
) -> bool {
    if j > i || wreck[i] || wreck[j] {
        return false;
    }
    let (a, b) = (&drivers[i], &drivers[j]);
    let rest = |d: &Driver| net.pieces[d.piece as usize].length as f64 - d.s;
    let first = if a.piece == b.piece {
        a.s > b.s
    } else if a.piece == b.next_piece {
        true
    } else {
        a.next_piece >= 0 && a.next_piece == b.next_piece && rest(a) < rest(b)
    };
    let near = || (pos[i][0] - pos[j][0]).hypot(pos[i][1] - pos[j][1]) < TWIN_RADIUS;
    first && near()
}

/// Centre distance at which two bodies touch: half of each length.
pub fn half_sum(a: &Driver, b: &Driver) -> f64 {
    0.5 * (a.length + b.length)
}

#[cfg(test)]
mod tests {
    use super::super::traffic_gaps::gaps;

    #[test]
    fn longer_leader_shortens_the_gap() {
        let pos = [[0.0, 0.0], [0.0, 12.0]];
        let head = [[0.0, 1.0], [0.0, 1.0]];
        let cars = gaps(&pos, &head, &[4.0, 4.0], &[], |_, _| false);
        let bus = gaps(&pos, &head, &[4.0, 13.0], &[], |_, _| false);
        assert!((cars[0] - 8.0).abs() < 1e-4);
        assert!((bus[0] - 3.5).abs() < 1e-4);
    }
}
