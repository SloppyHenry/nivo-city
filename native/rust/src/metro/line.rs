//! A track as it lies: pieces, distances and heights, ready for checking and meshing.

use super::curve::{Node, max_curvature};
use super::net::{Net, Track, pieces, worst};
use super::profile::{MAX_GRADE, Profile, Under};
use crate::alignment::element::Element;
use std::ops::Range;

/// Rail top of a flat station below the street in m.
pub const FLAT: f64 = -5.95;
/// Distance between cross-sections in m.
pub const STEP: f64 = 2.0;
/// Step for finding obstacles in m.
const SCAN: f64 = 4.0;

/// Water or another obstacle: a band along `a`-`b` the rail top must stay below.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Obstacle {
    pub a: [f64; 2],
    pub b: [f64; 2],
    pub half: f64,
    pub top: f64,
}

/// Cross-section position: pose and rail top.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Section {
    pub x: f64,
    pub z: f64,
    pub h: f64,
    pub y: f64,
    pub s: f64,
}

pub struct Line {
    pub nodes: Vec<Node>,
    /// None where no curve exists.
    pub pieces: Vec<Option<Vec<Element>>>,
    /// Distance of every node.
    pub at: Vec<f64>,
    pub profile: Profile,
}

impl Obstacle {
    /// Signed distance from the middle of the band.
    fn side(&self, p: [f64; 2]) -> f64 {
        let (dx, dz) = (self.b[0] - self.a[0], self.b[1] - self.a[1]);
        let l = dx.hypot(dz).max(1e-6);
        ((p[1] - self.a[1]) * dx - (p[0] - self.a[0]) * dz) / l
    }

    /// Quick test: nodes on both sides, or one so near that a curve could reach the band.
    fn near(&self, nodes: &[Node]) -> bool {
        nodes.windows(2).any(|w| {
            let (a, b) = (self.side(w[0].pos()), self.side(w[1].pos()));
            a * b <= 0.0 || a.abs().min(b.abs()) < self.half + 0.5 * w[0].dist(w[1].pos())
        })
    }

    /// Below 0 inside the band.
    fn outside(&self, x: f64, z: f64) -> f64 {
        self.side([x, z]).abs() - self.half
    }
}

/// Points and weights of the three-point Gauss rule on 0..1.
const GAUSS: [(f64, f64); 3] = [
    (0.112_701_665_379_258, 0.277_777_777_777_778),
    (0.5, 0.444_444_444_444_444),
    (0.887_298_334_620_742, 0.277_777_777_777_778),
];

/// Cross-sections (without height) from `a` along `els`, about `step` m apart. Each step
/// continues from the last one, so the time grows only with the length.
fn march(a: &Node, els: &[Element], step: f64, s0: f64) -> Vec<Section> {
    let (mut x, mut z, mut h, mut s) = (a.x, a.z, a.h, s0);
    let mut out = vec![Section { x, z, h, y: 0.0, s }];
    for e in els {
        let n = (e.len / step).ceil().max(1.0);
        let w = e.len / n;
        for i in 0..n as usize {
            let from = w * i as f64;
            for (u, g) in GAUSS {
                let t = h + e.dh(from + u * w);
                x += g * w * t.cos();
                z += g * w * t.sin();
            }
            s += w;
            let now = h + e.dh(from + w);
            out.push(Section {
                x,
                z,
                h: now,
                y: 0.0,
                s,
            });
        }
        h += e.dh(e.len);
    }
    out
}

impl Line {
    pub fn new(net: &Net, t: &Track, obstacles: &[Obstacle]) -> Self {
        let mut line = Self::flat(net, t);
        let supports = supports(net, t, &line.at);
        let under = line.crossings(obstacles);
        line.profile = Profile::new(&supports, &under);
        line
    }

    /// With the height supports the map stores.
    pub fn stored(net: &Net, t: &Track, supports: &[(f64, f64)]) -> Self {
        let mut line = Self::flat(net, t);
        line.profile = Profile::new(supports, &[]);
        line
    }

    /// Without heights.
    fn flat(net: &Net, t: &Track) -> Self {
        let nodes = net.nodes(t);
        let pieces = pieces(&nodes);
        let mut at = vec![0.0];
        for (i, p) in pieces.iter().enumerate() {
            let len = match p {
                Some(els) => els.iter().map(|e| e.len).sum(),
                None => nodes[i].dist(nodes[i + 1].pos()),
            };
            at.push(at[i] + len);
        }
        Self {
            nodes,
            pieces,
            at,
            profile: Profile::default(),
        }
    }

    pub fn length(&self) -> f64 {
        self.at.last().copied().unwrap_or(0.0)
    }

    /// Smallest radius in m; infinite if straight.
    pub fn radius(&self) -> f64 {
        let k = self
            .pieces
            .iter()
            .flatten()
            .fold(0.0, |m: f64, e| m.max(max_curvature(e)));
        if k > 1e-9 { 1.0 / k } else { f64::INFINITY }
    }

    /// Cross-sections of piece `i`, at most `step` m apart; the ends lie exactly on the nodes.
    pub fn sections(&self, i: usize, step: f64) -> Vec<Section> {
        let (a, b) = (&self.nodes[i], &self.nodes[i + 1]);
        let mut out = match &self.pieces[i] {
            Some(els) => march(a, els, step, self.at[i]),
            None => march(a, &[], step, self.at[i]),
        };
        if self.pieces[i].is_some() {
            out.pop();
        }
        let (x, z, h, s) = (b.x, b.z, b.h, self.at[i + 1]);
        out.push(Section { x, z, h, y: 0.0, s });
        for q in &mut out {
            q.y = self.profile.at(q.s);
        }
        out
    }

    /// Node of the curve at distance `s`.
    pub fn point(&self, s: f64) -> Option<Node> {
        let piece = self.at.partition_point(|v| *v <= s).checked_sub(1)?;
        super::shift::on_curve(self, piece.min(self.pieces.len() - 1), s)
    }

    /// Section closest to `p` and its piece.
    pub fn nearest(&self, p: [f64; 2]) -> Option<(usize, Section, f64)> {
        let mut best: Option<(usize, Section, f64)> = None;
        for i in 0..self.pieces.len() {
            for w in self.sections(i, SCAN).windows(2) {
                let q = between(&w[0], &w[1], p);
                let d = (q.x - p[0]).hypot(q.z - p[1]);
                if best.is_none_or(|b| d < b.2) {
                    best = Some((i, q, d));
                }
            }
        }
        best
    }

    /// Stretches below obstacles, with exact edges between the scan points.
    fn crossings(&self, obstacles: &[Obstacle]) -> Vec<Under> {
        if obstacles.is_empty() {
            return Vec::new();
        }
        let mut out = Vec::new();
        for o in obstacles.iter().filter(|o| o.near(&self.nodes)) {
            let all: Vec<Section> = (0..self.pieces.len())
                .flat_map(|i| self.sections(i, SCAN))
                .collect();
            let mut from = None;
            for w in all.windows(2) {
                let (a, b) = (o.outside(w[0].x, w[0].z), o.outside(w[1].x, w[1].z));
                let edge = w[0].s + (w[1].s - w[0].s) * (a / (a - b)).clamp(0.0, 1.0);
                if a > 0.0 && b <= 0.0 {
                    from = Some(edge);
                } else if a <= 0.0 && b > 0.0 {
                    out.push(Under {
                        from: from.take().unwrap_or(0.0),
                        to: edge,
                        top: o.top,
                    });
                }
            }
            if let Some(from) = from {
                out.push(Under {
                    from,
                    to: self.length(),
                    top: o.top,
                });
            }
        }
        out.retain(|u| u.to - u.from > 0.05);
        out
    }
}

/// Worst violation of a track: curves and lengths of the nodes `part`, then the grade.
pub fn bad_part(net: &Net, t: &Track, water: &[Obstacle], part: Range<usize>) -> f64 {
    let nodes = net.nodes(t);
    let end = part.end.min(nodes.len());
    let v = worst(&nodes[part.start.min(end)..end]);
    if v > 0.0 || (net.level(t) && !water.iter().any(|o| o.near(&nodes))) {
        return v;
    }
    let grade = Line::new(net, t, water).profile.steepest();
    v.max(grade / MAX_GRADE - 1.0)
}

pub fn bad_track(net: &Net, t: &Track, water: &[Obstacle]) -> f64 {
    bad_part(net, t, water, 0..usize::MAX)
}

/// Nearest place to `p` on the stretch from `a` to `b`.
fn between(a: &Section, b: &Section, p: [f64; 2]) -> Section {
    let (dx, dz) = (b.x - a.x, b.z - a.z);
    let l2 = (dx * dx + dz * dz).max(1e-9);
    let t = (((p[0] - a.x) * dx + (p[1] - a.z) * dz) / l2).clamp(0.0, 1.0);
    Section {
        x: a.x + dx * t,
        z: a.z + dz * t,
        h: a.h + crate::alignment::fit::wrap(b.h - a.h) * t,
        y: a.y + (b.y - a.y) * t,
        s: a.s + (b.s - a.s) * t,
    }
}

/// Heights that are given: stations and points set by hand. Open ends follow the next one.
fn supports(net: &Net, t: &Track, at: &[f64]) -> Vec<(f64, f64)> {
    let own = |side: Option<super::net::Side>| side.and_then(|s| net.station(s.0)).map(|s| s.y);
    let mut out = Vec::new();
    let shift = usize::from(t.a.is_some());
    if let Some(y) = own(t.a) {
        out.push((0.0, y));
    }
    for (i, p) in t.points.iter().enumerate() {
        if let Some(y) = p.y {
            out.push((at[i + shift], y));
        }
    }
    let end = at.last().copied().unwrap_or(0.0);
    if let Some(y) = own(t.b) {
        out.push((end, y));
    }
    let first = out.first().map_or(FLAT, |v| v.1);
    if out.first().is_none_or(|v| v.0 > 0.0) {
        out.insert(0, (0.0, first));
    }
    let (s, last) = out[out.len() - 1];
    if s < end {
        out.push((end, last));
    }
    out
}
