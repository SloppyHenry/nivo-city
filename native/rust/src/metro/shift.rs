//! Dragging points and stations; a grabbed track gets a new point there. A drag only touches the pieces next to the dragged part.

use super::curve::{Node, join};
use super::edit::Edit;
use super::hall::{apart, street};
use super::lead::Guide;
use super::line::{Line, bad_part, bad_track};
use super::net::{Net, Point, Station, Track};
use super::site::Site;
use super::snap::snap;
use crate::alignment::element::{Pose, end};

/// Something the pointer can take hold of.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum What {
    Station(u32),
    Point(u32, usize),
    /// Track, piece and distance along it.
    Track(u32, usize, f64),
}

pub struct Drag {
    pub what: What,
    /// Net at the start; a point inserted into a track is already part of it.
    pub net: Net,
    /// From the pointer to the center of the part, so nothing moves when it is grabbed.
    pub offset: [f64; 2],
    /// Heading a dragged station takes over from the street it lies on.
    pub turn: Option<f64>,
}

impl Edit {
    /// What lies at `p`: points first, then stations, then tracks.
    pub fn pick(&self, p: [f64; 2], radius: f64) -> Option<What> {
        let mut best: Option<(f64, What)> = None;
        for t in &self.net.tracks {
            for (i, q) in t.points.iter().enumerate() {
                let d = q.node.dist(p);
                if d < radius && best.is_none_or(|b| d < b.0) {
                    best = Some((d, What::Point(t.id, i)));
                }
            }
        }
        if let Some(b) = best {
            return Some(b.1);
        }
        if let Some(s) = self.net.stations.iter().find(|s| s.contains(p, 0.0)) {
            return Some(What::Station(s.id));
        }
        for t in &self.net.tracks {
            let near = Line::new(&self.net, t, None).nearest(p);
            if let Some((i, at, d)) = near.filter(|n| n.2 < radius.max(4.5))
                && best.is_none_or(|b| d < b.0)
            {
                best = Some((d, What::Track(t.id, i, at.s)));
            }
        }
        best.map(|b| b.1)
    }

    pub fn drag_start(&mut self, what: What, p: [f64; 2]) {
        let mut net = self.net.clone();
        let mut what = what;
        if let What::Track(id, piece, s) = what {
            let Some(i) = insert(&mut net, id, piece, s) else {
                return;
            };
            what = What::Point(id, i);
        }
        let Some(c) = center(&net, what) else {
            return;
        };
        let offset = [c[0] - p[0], c[1] - p[1]];
        self.guide = Guide::default();
        self.guide.good = Some(c);
        self.drag = Some(Drag {
            what,
            net,
            offset,
            turn: None,
        });
    }

    pub fn drag_to(&mut self, p: [f64; 2], radius: f64, free: bool) {
        let Some(mut d) = self.drag.take() else {
            return;
        };
        let want = [p[0] + d.offset[0], p[1] + d.offset[1]];
        let lines = self.street_lines();
        let r = if free { 1e-6 } else { radius };
        self.hit = snap(self.way, want, &lines, r, self.hit.target);
        d.turn = match d.what {
            What::Station(id) => d.net.station(id).and_then(|s| street(&lines, want, r, s.h)),
            _ => None,
        };
        let bad = |q: [f64; 2]| bad_move(&d, q, &self.site);
        if let Some(q) = self.guide.to(self.hit.pos, &bad) {
            self.hit.pos = q;
            self.shown = moved(&d, q, &self.site);
        }
        self.drag = Some(d);
    }

    pub fn drag_end(&mut self) {
        if self.drag.take().is_some() {
            let net = self.shown.clone();
            self.commit(net);
        }
    }
}

/// Violation when the dragged part of `d` lies at `q`; only what it can change.
fn bad_move(d: &Drag, q: [f64; 2], site: &Site) -> f64 {
    let net = moved(d, q, site);
    match d.what {
        What::Point(id, i) => {
            let Some(t) = net.tracks.iter().find(|t| t.id == id) else {
                return -1.0;
            };
            let at = i + usize::from(t.a.is_some());
            bad_part(&net, t, site, at.saturating_sub(2)..at + 3)
        }
        What::Station(id) => {
            let own = net.tracks.iter().filter(|t| touches(t, id));
            let v = own.fold(-1.0, |v: f64, t| v.max(bad_track(&net, t, site)));
            v.max(net.station(id).map_or(-1.0, |s| apart(&net, s, None)))
        }
        What::Track(..) => -1.0,
    }
}

pub fn touches(t: &Track, station: u32) -> bool {
    [t.a, t.b].iter().flatten().any(|s| s.0 == station)
}

fn center(net: &Net, what: What) -> Option<[f64; 2]> {
    match what {
        What::Station(id) => net.station(id).map(|s| [s.x, s.z]),
        What::Point(id, i) => {
            let t = net.tracks.iter().find(|t| t.id == id)?;
            t.points.get(i).map(|p| p.node.pos())
        }
        What::Track(..) => None,
    }
}

/// The net of `d` with the dragged part at `q`.
fn moved(d: &Drag, q: [f64; 2], site: &Site) -> Net {
    let mut net = d.net.clone();
    match d.what {
        What::Station(id) => {
            if let Some(old) = net.station(id).cloned() {
                let mut s = Station {
                    x: q[0],
                    z: q[1],
                    h: d.turn.unwrap_or(old.h),
                    ..old
                };
                s.y = site.rail(&s);
                net.set_station(s);
            }
        }
        What::Point(id, i) => {
            if let Some(at) = net.tracks.iter().position(|t| t.id == id) {
                let mut t = net.tracks[at].clone();
                let p = &mut t.points[i];
                (p.node.x, p.node.z) = (q[0], q[1]);
                p.fix = false;
                net.relax(&mut t, i);
                net.tracks[at] = t;
            }
        }
        What::Track(..) => {}
    }
    net
}

/// Puts a point onto track `id` at distance `s`, exactly on the curve. Returns its index.
pub fn insert(net: &mut Net, id: u32, piece: usize, s: f64) -> Option<usize> {
    let at = net.tracks.iter().position(|t| t.id == id)?;
    let line = Line::new(net, &net.tracks[at], None);
    let node = on_curve(&line, piece, s)?;
    let i = piece + 1 - usize::from(net.tracks[at].a.is_some());
    let mut p = Point::at(node.pos());
    p.node = node;
    net.tracks[at].points.insert(i, p);
    Some(i)
}

/// Node of the curve at distance `s` of `line`, which lies in `piece`.
pub fn on_curve(line: &Line, piece: usize, s: f64) -> Option<Node> {
    let a = &line.nodes[piece];
    let els = join(a, &line.nodes[piece + 1])?;
    let mut left = (s - line.at[piece]).max(0.0);
    let mut pose = Pose {
        x: a.x,
        z: a.z,
        h: a.h,
    };
    for e in &els {
        if left <= e.len {
            let p = e.at(pose, left);
            let k = e.k0 + (e.k1 - e.k0) * left / e.len.max(1e-9);
            return Some(Node {
                x: p.x,
                z: p.z,
                h: p.h,
                k,
            });
        }
        left -= e.len;
        pose = end(pose, std::slice::from_ref(e));
    }
    line.nodes.get(piece + 1).copied()
}
