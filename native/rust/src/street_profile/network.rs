//! Profiles for a whole street network.
//!
//! Line ends closer than [`SNAP`] m are one node with exactly one height, unless a stored
//! profile keeps them [`LEVEL_GAP`] m apart (street end above a tunnel). Node heights
//! come from the terrain and are made to keep every edge's grade limit at once:
//! `hi` = lowest and `lo` = highest cone over all nodes (shortest paths with edge
//! weight limit × usable length); their mean keeps all limits. Nodes on lines with a
//! stored profile are fixed; the free ones are clamped into the cones of the fixed
//! ones. Junctions (three or more arms) get a flat plateau on every arm, so no arm
//! reaches the junction surface with a step.

use std::cmp::Reverse;
use std::collections::{BinaryHeap, HashMap};

use super::field::Field;
use super::line::{self, LineSpec, MARGIN};

/// Line ends within this distance in m share a node (maps have junctions where an arm
/// ends up to ≈ 1.5 m beside the other street; the street graph joins those too).
pub const SNAP: f32 = 2.0;
/// From this height gap on (`StreetKind.MIN_GAP`) a stored line passes over or under another
/// line's end instead of meeting it, in m.
pub const LEVEL_GAP: f32 = 5.0;
/// Plateau beyond the band half width at junctions, in m.
pub const JUNCTION_MARGIN: f32 = 4.0;

/// Map node of a line that has none.
pub const NO_NODE: i32 = -1;
/// Map node of an end made by cutting a map line.
pub const CUT: i32 = -2;

/// One line of the network.
pub struct NetLine {
    /// Points (x, y, z); y only counts for `fixed` lines.
    pub pts: Vec<[f32; 3]>,
    pub fixed: bool,
    /// Forced bridge or tunnel: crossings with other lines are no junctions.
    pub separate: bool,
    /// Map nodes at both ends; lines with the same node always meet. [`NO_NODE`]: not from
    /// a map, meets everything at its ends; [`CUT`]: end of a piece cut from a map line.
    pub nodes: [i32; 2],
    pub limit: f32,
    /// Half width of street plus sidewalk in m.
    pub half: f32,
    /// Rounding half window in m.
    pub round: f32,
}

/// Heights for all lines: fixed lines unchanged, the others with a fresh profile.
pub fn solve(field: &Field, lines: &[NetLine]) -> Vec<Vec<[f32; 3]>> {
    let (ends, count) = cluster_ends(field, lines);
    let mut degree = vec![0usize; count];
    let mut plateau = vec![0.0f32; count];
    for (l, e) in lines.iter().zip(&ends) {
        for &n in e {
            degree[n] += 1;
            plateau[n] = plateau[n].max(l.half + JUNCTION_MARGIN);
        }
    }
    for (p, d) in plateau.iter_mut().zip(&degree) {
        if *d < 3 {
            *p = 0.0;
        }
    }
    let heights = node_heights(field, lines, &ends, count, &plateau);
    lines
        .iter()
        .zip(&ends)
        .map(|(l, e)| {
            if l.fixed || l.pts.len() < 2 {
                return l.pts.clone();
            }
            let xz: Vec<[f32; 2]> = l.pts.iter().map(|p| [p[0], p[2]]).collect();
            let spec = LineSpec {
                pts: &xz,
                ya: heights[e[0]],
                yb: heights[e[1]],
                limit: l.limit,
                flat_a: plateau[e[0]],
                flat_b: plateau[e[1]],
                round: l.round,
            };
            line::profile(field, &spec)
        })
        .collect()
}

/// Height of a line at one point.
#[derive(Clone, Copy)]
pub struct Level {
    y: f32,
    /// From a stored profile (otherwise the terrain there).
    given: bool,
    /// The line comes from a map, so shared nodes are known.
    mapped: bool,
}

impl Level {
    /// Level of `l` at its point `p`.
    pub fn of(field: &Field, l: &NetLine, p: [f32; 3]) -> Self {
        let y = if l.fixed {
            p[1]
        } else {
            field.target(p[0], p[2]).max(field.floor(p[0], p[2]))
        };
        Self {
            y,
            given: l.fixed,
            mapped: l.nodes[0] != NO_NODE,
        }
    }

    /// true if two points above each other belong to different streets.
    pub fn apart(self, o: Self) -> bool {
        self.mapped && o.mapped && (self.given || o.given) && (self.y - o.y).abs() >= LEVEL_GAP
    }
}

/// Nodes found so far: position, level and cells of [`SNAP`] m, and the index per map node.
#[derive(Default)]
struct Nodes {
    list: Vec<([f32; 2], Level)>,
    grid: HashMap<(i64, i64), Vec<usize>>,
    by_id: HashMap<i32, usize>,
}

impl Nodes {
    /// Index of the node for a line end at `q` on `level` with map node `id`.
    fn index_of(&mut self, q: [f32; 2], level: Level, id: i32) -> usize {
        let known = self.by_id.get(&id).copied().filter(|_| id >= 0);
        let n = known.or_else(|| self.find(q, level)).unwrap_or_else(|| {
            self.list.push((q, level));
            self.grid
                .entry(cell(q))
                .or_default()
                .push(self.list.len() - 1);
            self.list.len() - 1
        });
        if id >= 0 {
            self.by_id.insert(id, n);
        }
        if level.given && !self.list[n].1.given {
            self.list[n].1 = level;
        }
        n
    }

    fn find(&self, q: [f32; 2], level: Level) -> Option<usize> {
        let (cx, cz) = cell(q);
        let mut best: Option<(f32, usize)> = None;
        for dx in -1..=1 {
            for dz in -1..=1 {
                for &i in self.grid.get(&(cx + dx, cz + dz)).into_iter().flatten() {
                    let (p, other) = self.list[i];
                    let d = line::dist(p, q);
                    if d < SNAP && !level.apart(other) && best.is_none_or(|b| d < b.0) {
                        best = Some((d, i));
                    }
                }
            }
        }
        best.map(|b| b.1)
    }
}

/// Node index of both ends per line, and the node count.
fn cluster_ends(field: &Field, lines: &[NetLine]) -> (Vec<[usize; 2]>, usize) {
    let mut nodes = Nodes::default();
    let mut out = Vec::with_capacity(lines.len());
    for l in lines {
        let first = l.pts.first().copied().unwrap_or_default();
        let last = l.pts.last().copied().unwrap_or_default();
        let mut at = |p: [f32; 3], id| nodes.index_of([p[0], p[2]], Level::of(field, l, p), id);
        out.push([at(first, l.nodes[0]), at(last, l.nodes[1])]);
    }
    (out, nodes.list.len())
}

fn cell(q: [f32; 2]) -> (i64, i64) {
    ((q[0] / SNAP).floor() as i64, (q[1] / SNAP).floor() as i64)
}

/// One height per node within all edge limits (see module text).
fn node_heights(
    field: &Field,
    lines: &[NetLine],
    ends: &[[usize; 2]],
    count: usize,
    plateau: &[f32],
) -> Vec<f32> {
    let mut target = vec![f32::NAN; count];
    let mut fixed = vec![f32::NAN; count];
    let mut adj: Vec<Vec<(usize, f32)>> = vec![Vec::new(); count];
    for (l, e) in lines.iter().zip(ends) {
        if l.pts.len() < 2 {
            continue;
        }
        let ps = [l.pts[0], l.pts[l.pts.len() - 1]];
        for k in 0..2 {
            if target[e[k]].is_nan() {
                let (x, z) = (ps[k][0], ps[k][2]);
                target[e[k]] = field.target(x, z).max(field.floor(x, z));
            }
            if l.fixed && fixed[e[k]].is_nan() {
                fixed[e[k]] = ps[k][1];
            }
        }
        let xz: Vec<[f32; 2]> = l.pts.iter().map(|p| [p[0], p[2]]).collect();
        let usable = (line::length(&xz) - plateau[e[0]] - plateau[e[1]]).max(0.0);
        let w = l.limit.max(0.0) * MARGIN * usable;
        adj[e[0]].push((e[1], w));
        adj[e[1]].push((e[0], w));
    }
    let start: Vec<f32> = (0..count)
        .map(|i| {
            if fixed[i].is_nan() {
                target[i]
            } else {
                fixed[i]
            }
        })
        .collect();
    let hi = spread(&adj, &start, 1.0);
    let lo = spread(&adj, &start, -1.0);
    let only_fixed: Vec<f32> = fixed
        .iter()
        .map(|f| if f.is_nan() { f32::INFINITY } else { *f })
        .collect();
    let up = spread(&adj, &only_fixed, 1.0);
    let neg: Vec<f32> = fixed
        .iter()
        .map(|f| if f.is_nan() { f32::NEG_INFINITY } else { *f })
        .collect();
    let down = spread(&adj, &neg, -1.0);
    (0..count)
        .map(|i| {
            if !fixed[i].is_nan() {
                return fixed[i];
            }
            let mid = 0.5 * (hi[i] + lo[i]);
            if down[i] <= up[i] {
                mid.min(up[i]).max(down[i])
            } else {
                0.5 * (up[i] + down[i])
            }
        })
        .collect()
}

/// Multi-source shortest paths: `sign` 1 gives min(start_u + D(u, v)),
/// -1 gives max(start_u - D(u, v)).
fn spread(adj: &[Vec<(usize, f32)>], start: &[f32], sign: f32) -> Vec<f32> {
    let mut d: Vec<f32> = start.iter().map(|v| v * sign).collect();
    let mut heap: BinaryHeap<Reverse<(Key, usize)>> = d
        .iter()
        .enumerate()
        .filter(|(_, v)| v.is_finite())
        .map(|(i, v)| Reverse((Key(*v), i)))
        .collect();
    while let Some(Reverse((Key(dv), v))) = heap.pop() {
        if dv > d[v] {
            continue;
        }
        for &(u, w) in &adj[v] {
            if dv + w < d[u] {
                d[u] = dv + w;
                heap.push(Reverse((Key(d[u]), u)));
            }
        }
    }
    d.iter().map(|v| v * sign).collect()
}

/// Totally ordered f32 for the heap.
#[derive(PartialEq, Clone, Copy)]
struct Key(f32);

impl Eq for Key {}

impl PartialOrd for Key {
    fn partial_cmp(&self, o: &Self) -> Option<std::cmp::Ordering> {
        Some(self.cmp(o))
    }
}

impl Ord for Key {
    fn cmp(&self, o: &Self) -> std::cmp::Ordering {
        self.0.total_cmp(&o.0)
    }
}
