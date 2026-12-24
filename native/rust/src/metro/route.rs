//! The way of a line from its first to its last station, with the lane a train uses. Trains
//! keep right; before a last stop they change to the lane on which they leave again.

use super::doc::{Doc, Service};
use super::line::{Line, Section};
use super::net::Station;
use crate::alignment::fit::wrap;

/// Distance of a lane from the middle in m.
pub const LANE: f64 = 2.0;
/// Length of the lane change in m and its distance from the platform hall.
const CHANGE: f64 = 44.0;
const BEFORE: f64 = 4.0;
/// Distance between samples in m.
pub const STEP: f64 = 2.0;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Broken {
    /// Fewer than two stops.
    Short,
    /// No track between these two stations.
    Gap(u32, u32),
    /// The train would have to turn around in this station.
    Turn(u32),
}

pub struct Route {
    pub sections: Vec<Section>,
    /// Distance of every stop (middle of the station).
    pub stops: Vec<f64>,
    /// Stretches with a lane change: before the last and after the first stop.
    pub changes: [[f64; 2]; 2],
    /// Length of the lane up to every section, going back and going forward.
    along: [Vec<f64>; 2],
}

/// Point on a lane: position, rail top, heading of the route.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Spot {
    pub x: f64,
    pub y: f64,
    pub z: f64,
    pub h: f64,
}

/// One track on the way: number, whether it runs backwards, side it leaves and side it reaches.
struct Link {
    track: usize,
    back: bool,
    from: bool,
    to: bool,
}

fn link(doc: &Doc, a: u32, b: u32) -> Option<Link> {
    doc.stretches.iter().enumerate().find_map(|(track, t)| {
        let (p, q) = (t.track.a?, t.track.b?);
        let one = |back, from: bool, to: bool| Link {
            track,
            back,
            from,
            to,
        };
        if (p.0, q.0) == (a, b) {
            Some(one(false, p.1, q.1))
        } else if (p.0, q.0) == (b, a) {
            Some(one(true, q.1, p.1))
        } else {
            None
        }
    })
}

/// Section at `s` between two neighbouring samples of a smooth line.
pub fn blend(a: &Section, b: &Section, s: f64) -> Section {
    let len = b.s - a.s;
    let t = (s - a.s) / len;
    let turn = wrap(b.h - a.h);
    let h = a.h + turn * t;
    // The chord bulges towards the arc between two samples.
    let bulge = 0.5 * turn * t * (1.0 - t) * len;
    Section {
        x: a.x + (b.x - a.x) * t + h.sin() * bulge,
        y: a.y + (b.y - a.y) * t,
        z: a.z + (b.z - a.z) * t - h.cos() * bulge,
        h,
        s,
    }
}

fn turned(s: &Section, length: f64) -> Section {
    Section {
        h: wrap(s.h + std::f64::consts::PI),
        s: length - s.s,
        ..*s
    }
}

impl Route {
    pub fn new(doc: &Doc, service: &Service) -> Result<Self, Broken> {
        if service.stops.len() < 2 {
            return Err(Broken::Short);
        }
        let net = doc.net();
        let mut out = Self {
            sections: Vec::new(),
            stops: Vec::new(),
            changes: [[0.0; 2]; 2],
            along: [Vec::new(), Vec::new()],
        };
        let mut came: Option<bool> = None;
        for w in service.stops.windows(2) {
            let l = link(doc, w[0], w[1]).ok_or(Broken::Gap(w[0], w[1]))?;
            if came == Some(l.from) {
                return Err(Broken::Turn(w[0]));
            }
            came = Some(l.to);
            let hall = net.station(w[0]).ok_or(Broken::Gap(w[0], w[1]))?;
            out.hall(hall, l.from);
            let t = &doc.stretches[l.track];
            let line = Line::stored(&net, &t.track, &t.profile);
            let mut all: Vec<Section> = (0..line.pieces.len())
                .flat_map(|i| line.sections(i, STEP))
                .collect();
            if l.back {
                all = all.iter().rev().map(|s| turned(s, line.length())).collect();
            }
            out.add(&all);
        }
        let last = service.stops[service.stops.len() - 1];
        if let (Some(hall), Some(to)) = (net.station(last), came) {
            out.hall(hall, !to);
            out.changes = out.lane_changes(doc, service);
        }
        out.along = [false, true].map(|forward| out.lane_lengths(forward));
        Ok(out)
    }

    fn lane_lengths(&self, forward: bool) -> Vec<f64> {
        let mut out = vec![0.0];
        let mut old = self.spot(0.0, forward);
        for q in &self.sections[1..] {
            let new = self.spot(q.s, forward);
            out.push(out[out.len() - 1] + (new.x - old.x).hypot(new.z - old.z));
            old = new;
        }
        out
    }

    /// Place on the route that lies `d` m further along the lane; in a curve the inner lane
    /// is shorter than the middle, the outer one longer.
    pub fn further(&self, s: f64, d: f64, forward: bool) -> f64 {
        let along = &self.along[usize::from(forward)];
        let last = along.len() - 1;
        let i = self.sections.partition_point(|q| q.s <= s).clamp(1, last);
        let (a, b) = (self.sections[i - 1].s, self.sections[i].s);
        let from = along[i - 1] + (along[i] - along[i - 1]) * (s - a) / (b - a);
        let to = from + d;
        let j = along.partition_point(|l| *l <= to).clamp(1, last);
        let t = (to - along[j - 1]) / (along[j] - along[j - 1]);
        let (a, b) = (self.sections[j - 1].s, self.sections[j].s);
        a + (b - a) * t
    }

    fn lane_changes(&self, doc: &Doc, service: &Service) -> [[f64; 2]; 2] {
        let half = |i: usize| {
            let own = doc.halls.iter().find(|h| h.station.id == service.stops[i]);
            own.map_or(0.0, |h| 0.5 * h.station.len) + BEFORE
        };
        let n = self.stops.len() - 1;
        let (first, last) = (self.stops[0] + half(0), self.stops[n] - half(n));
        [[last - CHANGE, last], [first, first + CHANGE]]
    }

    pub fn length(&self) -> f64 {
        self.sections.last().map_or(0.0, |s| s.s)
    }

    /// Adds a station that the train leaves on side `forward`.
    fn hall(&mut self, s: &Station, forward: bool) {
        let (a, b) = (s.end(!forward), s.end(forward));
        let at = |n: &super::curve::Node, d: f64| Section {
            x: n.x,
            z: n.z,
            h: b.h,
            y: s.y,
            s: d,
        };
        let from = self.length();
        self.stops.push(from + 0.5 * s.len);
        self.add(&[at(&a, 0.0), at(&b, s.len)]);
    }

    fn add(&mut self, all: &[Section]) {
        let from = self.length();
        for q in all {
            let s = from + q.s;
            if self.sections.last().is_none_or(|l| s > l.s + 1e-6) {
                self.sections.push(Section { s, ..*q });
            }
        }
    }

    /// Offset to the right of the route for a train going forward or back.
    pub fn lane(&self, s: f64, forward: bool) -> f64 {
        let [end, start] = self.changes;
        let share = |r: [f64; 2]| {
            let t = ((s - r[0]) / (r[1] - r[0]).max(1.0)).clamp(0.0, 1.0);
            t * t * t * (10.0 + t * (6.0 * t - 15.0))
        };
        if forward {
            LANE * (1.0 - 2.0 * share(end))
        } else {
            LANE * (1.0 - 2.0 * share(start))
        }
    }

    pub fn spot(&self, s: f64, forward: bool) -> Spot {
        let i = self.sections.partition_point(|q| q.s <= s);
        let i = i.clamp(1, self.sections.len() - 1);
        let q = blend(&self.sections[i - 1], &self.sections[i], s);
        let lane = self.lane(s, forward);
        Spot {
            x: q.x - q.h.sin() * lane,
            y: q.y,
            z: q.z + q.h.cos() * lane,
            h: q.h,
        }
    }

    /// Curvature (1/m) of the middle line around `s`.
    pub fn bend(&self, s: f64) -> f64 {
        let i = self.sections.partition_point(|q| q.s <= s);
        let i = i.clamp(1, self.sections.len() - 1);
        let (a, b) = (&self.sections[i - 1], &self.sections[i]);
        wrap(b.h - a.h).abs() / (b.s - a.s)
    }

    /// Whether `s` lies where a lane is changed.
    pub fn changes_at(&self, s: f64) -> bool {
        self.changes.iter().any(|r| s > r[0] && s < r[1])
    }
}
