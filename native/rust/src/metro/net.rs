//! Stations and tracks of the subway. A track is a list of points between two ends; an end
//! is a station side or open. The curve itself is never stored, it follows from the points.

use super::bend::{Tie, open_end, settle};
use super::curve::{Node, join, max_curvature};
use crate::alignment::element::Element;

/// Smallest curve radius in m.
pub const MIN_RADIUS: f64 = 60.0;
/// Shortest piece between two points in m.
pub const MIN_PIECE: f64 = 12.0;
/// Room across the axis that a station and a tunnel need in m.
pub const STATION_HALF: f64 = 8.2;

#[derive(Clone, Debug, PartialEq)]
pub struct Station {
    pub id: u32,
    pub x: f64,
    pub z: f64,
    /// Heading of the axis (rad).
    pub h: f64,
    /// Height of the rail top in m.
    pub y: f64,
    pub len: f64,
}

/// Station side: `true` lies in the direction of the axis.
pub type Side = (u32, bool);

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Point {
    pub node: Node,
    /// Height set by hand; None follows the neighbors.
    pub y: Option<f64>,
    /// Heading was set by a straight piece and stays.
    pub fix: bool,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Track {
    pub id: u32,
    pub a: Option<Side>,
    pub b: Option<Side>,
    pub points: Vec<Point>,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Net {
    pub next: u32,
    pub stations: Vec<Station>,
    pub tracks: Vec<Track>,
}

impl Station {
    /// End of the platform hall as a node that leads out of the station.
    pub fn end(&self, forward: bool) -> Node {
        let d = if forward { 0.5 } else { -0.5 } * self.len;
        let n = Node {
            x: self.x + self.h.cos() * d,
            z: self.z + self.h.sin() * d,
            h: self.h,
            k: 0.0,
        };
        if forward { n } else { n.reversed() }
    }

    /// Distance of `p` along and across the axis.
    pub fn local(&self, p: [f64; 2]) -> [f64; 2] {
        let (dx, dz) = (p[0] - self.x, p[1] - self.z);
        let (c, s) = (self.h.cos(), self.h.sin());
        [dx * c + dz * s, dz * c - dx * s]
    }

    pub fn contains(&self, p: [f64; 2], more: f64) -> bool {
        let l = self.local(p);
        l[0].abs() < self.len * 0.5 + more && l[1].abs() < STATION_HALF + more
    }
}

impl Track {
    pub fn nodes_count(&self) -> usize {
        self.points.len() + usize::from(self.a.is_some()) + usize::from(self.b.is_some())
    }

    /// The same track running the other way.
    pub fn turn_around(&mut self) {
        std::mem::swap(&mut self.a, &mut self.b);
        self.points.reverse();
        for p in &mut self.points {
            p.node = p.node.reversed();
        }
    }
}

impl Point {
    pub fn at(p: [f64; 2]) -> Self {
        Self {
            node: Node {
                x: p[0],
                z: p[1],
                h: 0.0,
                k: 0.0,
            },
            y: None,
            fix: false,
        }
    }
}

impl Net {
    pub fn station(&self, id: u32) -> Option<&Station> {
        self.stations.iter().find(|s| s.id == id)
    }

    pub fn track_mut(&mut self, id: u32) -> Option<&mut Track> {
        self.tracks.iter_mut().find(|t| t.id == id)
    }

    pub fn new_id(&mut self) -> u32 {
        self.next += 1;
        self.next
    }

    fn end(&self, side: Option<Side>) -> Option<Node> {
        side.and_then(|(id, fwd)| self.station(id).map(|s| s.end(fwd)))
    }

    /// All nodes of `t` from start to end, stations included.
    pub fn nodes(&self, t: &Track) -> Vec<Node> {
        let mut out = Vec::with_capacity(t.points.len() + 2);
        out.extend(self.end(t.a));
        out.extend(t.points.iter().map(|p| p.node));
        out.extend(self.end(t.b).map(|n| n.reversed()));
        out
    }

    /// Whether all given heights of `t` are the same.
    pub fn level(&self, t: &Track) -> bool {
        let halls = [t.a, t.b].into_iter().flatten();
        let mut all = halls
            .filter_map(|s| self.station(s.0).map(|s| s.y))
            .chain(t.points.iter().filter_map(|p| p.y));
        let first = all.next();
        all.all(|y| Some(y) == first)
    }

    /// Whether another track already uses this station side.
    pub fn taken(&self, side: Side) -> bool {
        self.tracks
            .iter()
            .any(|t| t.a == Some(side) || t.b == Some(side))
    }

    /// Solves point `i` of `t` from its neighbors, then an open end right next to it.
    pub fn relax(&self, t: &mut Track, i: usize) {
        let nodes = self.nodes(t);
        let at = i + usize::from(t.a.is_some());
        let last = nodes.len() - 1;
        if at == 0 || at == last {
            if last > 0 && !t.points[i].fix {
                let next = if at == 0 { &nodes[1] } else { &nodes[last - 1] };
                t.points[i].node = open_end(t.points[i].node.pos(), next, at == 0);
            }
            return;
        }
        let tie = |j: usize| {
            let open = (j == 0 && t.a.is_none()) || (j == last && t.b.is_none());
            let held = !open || t.points[j - usize::from(t.a.is_some())].fix;
            if held {
                Tie::Held(nodes[j])
            } else {
                Tie::Free(nodes[j].pos())
            }
        };
        if !t.points[i].fix {
            t.points[i].node = settle(nodes[at].pos(), tie(at - 1), tie(at + 1));
        }
        if at == 1 && t.a.is_none() {
            self.relax_open(t, 0);
        }
        if at + 1 == last && t.b.is_none() {
            self.relax_open(t, t.points.len() - 1);
        }
    }

    fn relax_open(&self, t: &mut Track, i: usize) {
        if t.points[i].fix {
            return;
        }
        let nodes = self.nodes(t);
        let first = i == 0;
        let next = if first {
            nodes[1]
        } else {
            nodes[nodes.len() - 2]
        };
        t.points[i].node = open_end(t.points[i].node.pos(), &next, first);
    }

    /// Solves all points again and again until the whole track lies as calmly as possible.
    pub fn smooth(&self, t: &mut Track) {
        for _ in 0..40 {
            for i in 0..t.points.len() {
                self.relax(t, i);
            }
        }
    }
}

/// Pieces between neighboring nodes; None where no curve exists.
pub fn pieces(nodes: &[Node]) -> Vec<Option<Vec<Element>>> {
    nodes.windows(2).map(|w| join(&w[0], &w[1])).collect()
}

/// How far a piece breaks the rules: 0 or less is fine, grows steadily with the violation.
pub fn violation(a: &Node, b: &Node) -> f64 {
    let short = 1.0 - a.dist(b.pos()) / MIN_PIECE;
    match join(a, b) {
        Some(els) => short.max(max_curvature(&els) * MIN_RADIUS - 1.0),
        None => short.max(4.0),
    }
}

/// Worst violation along `nodes`.
pub fn worst(nodes: &[Node]) -> f64 {
    nodes
        .windows(2)
        .fold(-1.0, |m, w| m.max(violation(&w[0], &w[1])))
}
