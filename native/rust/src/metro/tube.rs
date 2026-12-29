//! The way of a tunnel between two stations, and where a line changes its lane in it.

use super::line::{Line, Section};
use super::route::{Route, blend};

/// Turn (rad per m) below which a track counts as straight.
const STRAIGHT: f64 = 1e-6;
/// Half length without pillars around the middle of a lane change in m.
pub const OPEN: f64 = 24.0;

pub struct Path {
    at: Vec<Section>,
}

impl Path {
    pub fn new(line: &Line, step: f64) -> Self {
        let mut at: Vec<Section> = Vec::new();
        for i in 0..line.pieces.len() {
            for q in line.sections(i, step) {
                if at.last().is_none_or(|l| q.s > l.s + 1e-6) {
                    at.push(q);
                }
            }
        }
        Self { at }
    }

    pub fn length(&self) -> f64 {
        self.at.last().map_or(0.0, |s| s.s)
    }

    pub fn at(&self, s: f64) -> Section {
        let i = self.at.partition_point(|q| q.s <= s);
        let i = i.clamp(1, self.at.len() - 1);
        blend(&self.at[i - 1], &self.at[i], s)
    }

    /// Place on the track beside `p` (xz) and how far right of it `p` is; None beyond its ends.
    pub fn nearest(&self, p: [f64; 2]) -> Option<(Section, f64)> {
        let mut best: Option<(Section, f64)> = None;
        for w in self.at.windows(2) {
            let (a, d) = (&w[0], [w[1].x - w[0].x, w[1].z - w[0].z]);
            let long = (d[0] * d[0] + d[1] * d[1]).max(1e-12);
            let t = ((p[0] - a.x) * d[0] + (p[1] - a.z) * d[1]) / long;
            // A little more, else the outer side of a bend has gaps.
            if !(-0.5..=1.5).contains(&t) {
                continue;
            }
            let q = blend(a, &w[1], a.s + t.clamp(0.0, 1.0) * (w[1].s - a.s));
            let across = (p[1] - q.z) * q.h.cos() - (p[0] - q.x) * q.h.sin();
            let far = (p[0] - q.x).hypot(p[1] - q.z);
            if best.is_none_or(|b| far < (p[0] - b.0.x).hypot(p[1] - b.0.z)) {
                best = Some((q, across));
            }
        }
        best
    }

    pub fn straight(&self, a: f64, b: f64) -> bool {
        let near = |q: &&Section| q.s >= a - 4.0 && q.s <= b + 4.0;
        let all: Vec<&Section> = self.at.iter().filter(near).collect();
        let grade = |w: &[&Section]| (w[1].y - w[0].y) / (w[1].s - w[0].s);
        let grades: Vec<f64> = all.windows(2).map(grade).collect();
        all.windows(2)
            .all(|w| (w[1].h - w[0].h).abs() < STRAIGHT * (w[1].s - w[0].s))
            && grades.windows(2).all(|g| (g[1] - g[0]).abs() < 1e-5)
    }
}

/// Middle of the lane changes of `route` (xz).
pub fn open_spots(route: &Route) -> Vec<[f64; 2]> {
    let middle = |r: &[f64; 2]| {
        let q = route.spot(0.5 * (r[0] + r[1]), true);
        [q.x, q.z]
    };
    route.changes.iter().map(middle).collect()
}

/// Sections along the lane on which trains change over: at the end (0) or the start (1).
pub fn change(route: &Route, which: usize) -> Vec<Section> {
    let [a, b] = route.changes[which];
    let n = (b - a).ceil().max(1.0) as usize;
    let spot = |s: f64| route.spot(s, which == 0);
    (0..=n)
        .map(|i| {
            let s = a + (b - a) * i as f64 / n as f64;
            let (p, q, r) = (spot(s - 0.1), spot(s), spot(s + 0.1));
            Section {
                x: q.x,
                z: q.z,
                h: (r.z - p.z).atan2(r.x - p.x),
                y: q.y,
                s,
            }
        })
        .collect()
}
