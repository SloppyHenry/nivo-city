//! Waiting at a light as people really do: each takes a spot along the kerb, in rows
//! across the sidewalk, facing the street, instead of all piling onto the corner node.
//! Spots are handed out per sidewalk node and given back when the person crosses or
//! is moved; two spots (of any crossing at that corner) never lie on top of each other.
//! On green the front row goes first, the others follow staggered, and everybody
//! crosses on their own line, keeping to the right of the crossing.

use std::collections::HashMap;

use super::crowd_graph::Graph;
use super::crowd_social::right;
use super::crowd_traits::unit;

/// Gap (m) between two spots side by side and between two rows.
pub const COL: f32 = 0.85;
pub const ROW: f32 = 0.8;
/// Spots per row, rows in the formation, and rows further back once it is full.
const COLS: usize = 3;
const ROWS: usize = 5;
const SPILL: usize = 8;
/// Two waiting people (or a person and a companion) stand at least this far apart (m).
const APART: f32 = 0.62;
/// Random shift of a spot (m), so the rows don't look drawn with a ruler.
const JITTER: f32 = 0.12;
/// Delay (s) per row and at most at random before stepping off at green.
pub const ROW_DELAY: f32 = 0.45;
pub const START_JITTER: f32 = 0.5;
/// Crossing: share of the lateral spot offset kept, and the shift to the right (m).
const KEEP_LANE: f32 = 0.5;
const KEEP_RIGHT: f32 = 0.45;
const MAX_LANE: f32 = 1.1;

/// Taken spots per sidewalk node: (person id, spot).
#[derive(Default, Clone, Debug)]
pub struct Kerbs {
    taken: HashMap<i32, Vec<(i64, [f32; 2])>>,
}

fn norm(v: [f32; 2]) -> [f32; 2] {
    let l = (v[0] * v[0] + v[1] * v[1]).sqrt();
    if l > 1e-6 {
        [v[0] / l, v[1] / l]
    } else {
        [0.0, 1.0]
    }
}

/// Way across from `node` to `to` and the side (-1, 0, 1 along [`right`]) where the
/// sidewalk continues: there the rows spread out; 0 = both sides.
fn frame(g: &Graph, node: i32, to: i32) -> ([f32; 2], [f32; 2], f32) {
    let p = g.nodes[node as usize];
    let q = g.nodes[to as usize];
    let d = norm([q[0] - p[0], q[1] - p[1]]);
    let r = right(d);
    let mut s = 0.0;
    for &n in &g.neighbors[node as usize] {
        if g.crossing_between(node, n) >= 0 {
            continue;
        }
        let m = g.nodes[n as usize];
        let e = norm([m[0] - p[0], m[1] - p[1]]);
        s += e[0] * r[0] + e[1] * r[1];
    }
    let side = if s > 0.3 {
        1.0
    } else if s < -0.3 {
        -1.0
    } else {
        0.0
    };
    (d, r, side)
}

/// Spot `k` in front of crossing `node` → `to` for person `id`.
fn spot(g: &Graph, node: i32, to: i32, k: usize, id: i64) -> [f32; 2] {
    let (d, r, side) = frame(g, node, to);
    let (row, col) = ((k / COLS) as f32, k % COLS);
    let lat = if side == 0.0 {
        [0.0, 1.0, -1.0][col] * COL
    } else {
        side * col as f32 * COL
    };
    let jx = (unit(id, 31) * 2.0 - 1.0) * JITTER;
    let jz = (unit(id, 32) * 2.0 - 1.0) * JITTER;
    let back = row * ROW + jz.abs();
    let p = g.nodes[node as usize];
    [
        p[0] + r[0] * (lat + jx) - d[0] * back,
        p[1] + r[1] * (lat + jx) - d[1] * back,
    ]
}

/// Where the companions of a person at `at` facing `d` stand (like `Crowd::advance`).
fn party(at: [f32; 2], d: [f32; 2], offs: &[[f32; 2]]) -> Vec<[f32; 2]> {
    let side = [d[1], -d[0]];
    let mut out = vec![at];
    for o in offs {
        out.push([
            at[0] + side[0] * o[0] + d[0] * o[1],
            at[1] + side[1] * o[0] + d[1] * o[1],
        ]);
    }
    out
}

impl Kerbs {
    /// A free spot for person `id` (with companions at `offs`) waiting at `node` to cross
    /// to `to`, and its row; taken now. A full formation spills into rows further back.
    pub fn take(
        &mut self,
        g: &Graph,
        node: i32,
        to: i32,
        id: i64,
        offs: &[[f32; 2]],
    ) -> ([f32; 2], usize) {
        self.give_back(node, id);
        let (d, _, _) = frame(g, node, to);
        let list = self.taken.entry(node).or_default();
        for k in 0..COLS * (ROWS + SPILL) {
            let at = spot(g, node, to, k, id);
            let all = party(at, d, offs);
            let free = all.iter().all(|a| {
                list.iter().all(|(_, b)| {
                    let v = [a[0] - b[0], a[1] - b[1]];
                    v[0] * v[0] + v[1] * v[1] >= APART * APART
                })
            });
            if free {
                list.extend(all.into_iter().map(|a| (id, a)));
                return (at, k / COLS);
            }
        }
        (spot(g, node, to, COLS * (ROWS + SPILL), id), ROWS + SPILL)
    }

    /// Gives back the spots person `id` took at `node`.
    pub fn give_back(&mut self, node: i32, id: i64) {
        if let Some(list) = self.taken.get_mut(&node) {
            list.retain(|(who, _)| *who != id);
        }
    }

    /// Spots taken at `node` (tests, measurements).
    pub fn count(&self, node: i32) -> usize {
        self.taken.get(&node).map_or(0, |l| l.len())
    }
}

/// Delay (s) before person `id` in row `row` steps off at green.
pub fn delay(row: usize, id: i64, patience: f32) -> f32 {
    row as f32 * ROW_DELAY + unit(id, 33) * START_JITTER * (0.5 + patience)
}

/// Point on the far side to cross to from `at` (waiting at `node`, crossing to `to`):
/// the own line across, shifted to the right so both directions pass each other.
pub fn aim(g: &Graph, node: i32, to: i32, at: [f32; 2]) -> [f32; 2] {
    let (_, r, _) = frame(g, node, to);
    let p = g.nodes[node as usize];
    let lat = (at[0] - p[0]) * r[0] + (at[1] - p[1]) * r[1];
    let lane = (lat * KEEP_LANE + KEEP_RIGHT).clamp(-MAX_LANE, MAX_LANE);
    let q = g.nodes[to as usize];
    [q[0] + r[0] * lane, q[1] + r[1] * lane]
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A corner: crossings to the west (1) and to the south (2), sidewalks east and north.
    fn corner() -> Graph {
        let mut g = Graph {
            nodes: vec![
                [0.0, 0.0],
                [-12.0, 0.0],
                [0.0, -12.0],
                [13.0, 0.0],
                [0.0, 13.0],
            ],
            neighbors: vec![vec![1, 2, 3, 4], vec![0], vec![0], vec![0], vec![0]],
            ..Default::default()
        };
        g.crossings.insert((0, 1), 0);
        g.crossings.insert((0, 2), 1);
        g
    }

    #[test]
    fn waiting_people_spread_over_the_corner_without_overlap() {
        let g = corner();
        let mut k = Kerbs::default();
        let mut spots = Vec::new();
        for id in 0..24 {
            let to = if id % 2 == 0 { 1 } else { 2 };
            spots.push(k.take(&g, 0, to, id, &[]).0);
        }
        for a in 0..spots.len() {
            for b in a + 1..spots.len() {
                let v = [spots[a][0] - spots[b][0], spots[a][1] - spots[b][1]];
                assert!(v[0].hypot(v[1]) >= APART - 1e-3, "{a} {b} too close");
            }
            // Never out on the street (west of x = 0.2 or south of z = -0.2 at the corner).
            assert!(spots[a][0] > -0.2 && spots[a][1] > -0.2, "{:?}", spots[a]);
        }
        k.give_back(0, 3);
        assert_eq!(k.count(0), 23);
    }

    #[test]
    fn crossers_keep_right() {
        let g = corner();
        // Waiting on the node, crossing west: the aim lies right of the way (north).
        let a = aim(&g, 0, 1, [0.0, 0.0]);
        let r = right([-1.0, 0.0]);
        assert!((a[0] + 12.0) * r[0] + a[1] * r[1] > 0.3);
    }
}
