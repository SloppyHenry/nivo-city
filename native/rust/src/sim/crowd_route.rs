//! Pathfinding on the sidewalk graph: people pick a destination (leaning toward busy
//! places) and walk the shortest way there with A*, instead of turning at random at
//! every junction. Crossing a street costs extra, so nobody zigzags over the road.

use std::cmp::Ordering;
use std::collections::BinaryHeap;

use super::crowd_graph::Graph;
use super::rng::GodotRng;

/// Extra cost of a street crossing in metres (waiting at the light, detour feeling).
const CROSSING_COST: f32 = 12.0;
/// Destinations closer than this (straight line, m) are not worth a trip.
const MIN_TRIP: f32 = 25.0;
/// Weight of a node without anything around it: such places are rarely a destination;
/// people head where buildings and places are.
pub(super) const GOAL_BASE: f32 = 0.03;
/// Tries to find a destination far enough away before taking any.
const PICK_TRIES: usize = 8;
/// Distance (m) from which a destination gets noticeably less likely (near ones first).
const GOAL_RANGE: f32 = 90.0;

#[derive(PartialEq)]
struct Open {
    f: f32,
    node: i32,
}

impl Eq for Open {}

impl Ord for Open {
    fn cmp(&self, o: &Self) -> Ordering {
        // Min-heap on f; ties by node for a stable order.
        o.f.total_cmp(&self.f).then_with(|| o.node.cmp(&self.node))
    }
}

impl PartialOrd for Open {
    fn partial_cmp(&self, o: &Self) -> Option<Ordering> {
        Some(self.cmp(o))
    }
}

fn dist(g: &Graph, a: i32, b: i32) -> f32 {
    let (p, q) = (g.nodes[a as usize], g.nodes[b as usize]);
    ((p[0] - q[0]).powi(2) + (p[1] - q[1]).powi(2)).sqrt()
}

/// Shortest way from `from` to `to` (A*), without `from`, ending with `to`.
/// `None` if `to` cannot be reached.
pub(super) fn find(g: &Graph, from: i32, to: i32) -> Option<Vec<i32>> {
    let n = g.nodes.len();
    if from < 0 || to < 0 || from as usize >= n || to as usize >= n {
        return None;
    }
    if from == to {
        return Some(Vec::new());
    }
    let mut cost = vec![f32::INFINITY; n];
    let mut came = vec![-1i32; n];
    let mut heap = BinaryHeap::new();
    cost[from as usize] = 0.0;
    heap.push(Open {
        f: dist(g, from, to),
        node: from,
    });
    while let Some(Open { f, node }) = heap.pop() {
        if node == to {
            let mut path = vec![to];
            let mut c = came[to as usize];
            while c != from {
                path.push(c);
                c = came[c as usize];
            }
            path.reverse();
            return Some(path);
        }
        let here = cost[node as usize];
        if f > here + dist(g, node, to) + 1e-3 {
            continue; // stale entry
        }
        for &nb in &g.neighbors[node as usize] {
            let mut step = dist(g, node, nb);
            if g.crossing_between(node, nb) >= 0 {
                step += CROSSING_COST;
            }
            let c = here + step;
            if c < cost[nb as usize] {
                cost[nb as usize] = c;
                came[nb as usize] = node;
                heap.push(Open {
                    f: c + dist(g, nb, to),
                    node: nb,
                });
            }
        }
    }
    None
}

/// A destination for someone at `from` (only without places to go to): weighted by pull
/// and nearness, preferring ones at least [`MIN_TRIP`] away.
pub(super) fn pick_goal(g: &Graph, from: i32, rng: &mut GodotRng, pull: &[f32]) -> i32 {
    let n = g.nodes.len();
    if n < 2 {
        return from;
    }
    let weight = |i: usize| {
        let d = dist(g, from, i as i32) / GOAL_RANGE;
        (GOAL_BASE + pull.get(i).copied().unwrap_or(0.0).max(0.0)) / (1.0 + d * d)
    };
    let total: f32 = (0..n).map(weight).sum();
    let mut best = from;
    for _ in 0..PICK_TRIES {
        let mut pick = rng.randf() as f32 * total;
        let mut cand = n - 1;
        for i in 0..n {
            pick -= weight(i);
            if pick <= 0.0 {
                cand = i;
                break;
            }
        }
        let cand = cand as i32;
        if cand == from {
            continue;
        }
        best = cand;
        if dist(g, from, cand) >= MIN_TRIP {
            break;
        }
    }
    best
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;

    /// 0 - 1 - 2
    /// |       |
    /// 3 ----- 4    (1-2 is a crossing)
    fn grid() -> Graph {
        Graph {
            nodes: vec![
                [0.0, 0.0],
                [10.0, 0.0],
                [20.0, 0.0],
                [0.0, 10.0],
                [20.0, 10.0],
            ],
            neighbors: vec![vec![1, 3], vec![0, 2], vec![1, 4], vec![0, 4], vec![2, 3]],
            crossings: HashMap::from([((1, 2), 0)]),
            sidewalk_y: 0.0,
        }
    }

    #[test]
    fn shortest_way() {
        let g = grid();
        assert_eq!(find(&g, 0, 1), Some(vec![1]));
        assert_eq!(find(&g, 3, 4), Some(vec![4]));
        assert_eq!(find(&g, 0, 0), Some(vec![]));
    }

    #[test]
    fn avoids_crossing_when_cheaper() {
        let g = grid();
        // Over the crossing: 20 + 12 = 32; around: 10 + 20 + 10 = 40 → still the crossing.
        assert_eq!(find(&g, 0, 2), Some(vec![1, 2]));
        // From 1 to 4: crossing 10+12+10 = 32, around 10+10+20 = 40.
        assert_eq!(find(&g, 1, 4), Some(vec![2, 4]));
    }

    #[test]
    fn unreachable() {
        let mut g = grid();
        g.nodes.push([50.0, 50.0]);
        g.neighbors.push(vec![]);
        assert_eq!(find(&g, 0, 5), None);
        assert_eq!(find(&g, 0, 99), None);
    }
}
