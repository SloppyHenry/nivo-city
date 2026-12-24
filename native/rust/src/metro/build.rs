//! Whole building steps on the net without a pointer: connecting two stations, moving one,
//! taking one out. Editor and map server use the same.

use super::line::{Line, bad_track};
use super::net::{Net, Point, Side, Station, Track};
use super::shift::touches;
use super::site::Site;

/// A place the track shall run through, with its rail top if that is given.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Via {
    pub p: [f64; 2],
    pub y: Option<f64>,
}

/// A possible track between two stations.
pub struct Choice {
    pub track: Track,
    /// Violation of curve, length and grade rules; 0 or less is fine.
    pub bad: f64,
    pub cost: f64,
    /// Distance between the two station ends.
    pub gap: f64,
}

/// Places of the detour tried between two stations: share of the way, and metres beside it.
const SHARES: [f64; 3] = [0.5, 0.3, 0.7];
const BESIDE: [f64; 6] = [20.0, 40.0, 70.0, 110.0, 160.0, 220.0];

impl Net {
    /// Calmest track from station `a` to `b` through `via` over free station sides: the best
    /// allowed one, else the least bad one. None if one of them has no free side.
    pub fn calmest(&self, a: u32, b: u32, via: &[Via], site: &Site) -> Option<Choice> {
        let mut best: Option<Choice> = None;
        for (from, to) in [(false, false), (false, true), (true, false), (true, true)] {
            let ends: [Side; 2] = [(a, from), (b, to)];
            if ends.iter().any(|s| self.taken(*s)) {
                continue;
            }
            let c = self.choice(ends, via, site);
            let rank = |c: &Choice| (c.bad.max(0.0), c.cost);
            if best.as_ref().is_none_or(|b| rank(&c) < rank(b)) {
                best = Some(c);
            }
        }
        best
    }

    fn choice(&self, ends: [Side; 2], via: &[Via], site: &Site) -> Choice {
        let point = |v: &Via| Point {
            y: v.y,
            ..Point::at(v.p)
        };
        let mut track = Track {
            id: 0,
            a: Some(ends[0]),
            b: Some(ends[1]),
            points: via.iter().map(point).collect(),
        };
        self.smooth(&mut track);
        let line = Line::new(self, &track, None);
        let nodes = &line.nodes;
        Choice {
            bad: bad_track(self, &track, site),
            cost: line.length() + 3000.0 / line.radius(),
            gap: nodes[0].dist(nodes[nodes.len() - 1].pos()),
            track,
        }
    }

    /// Like [`Net::calmest`]; if that breaks a rule or `free` refuses it, a way around over one
    /// more point is looked for. The shortest detour wins.
    pub fn connect(
        &self,
        a: u32,
        b: u32,
        via: &[Via],
        site: &Site,
        free: &dyn Fn(&Track) -> bool,
    ) -> Option<Choice> {
        let direct = self.calmest(a, b, via, site)?;
        let good = |c: &Choice| c.bad <= 0.0 && free(&c.track);
        if !via.is_empty() || good(&direct) {
            return Some(direct);
        }
        let (p, q) = (self.station(a)?, self.station(b)?);
        let (dx, dz) = (q.x - p.x, q.z - p.z);
        let l = dx.hypot(dz).max(1.0);
        for off in BESIDE {
            let mut best: Option<Choice> = None;
            for share in SHARES {
                for side in [off, -off] {
                    let at = [
                        p.x + dx * share - dz / l * side,
                        p.z + dz * share + dx / l * side,
                    ];
                    let c = self.calmest(a, b, &[Via { p: at, y: None }], site);
                    if let Some(c) = c.filter(good)
                        && best.as_ref().is_none_or(|b| c.cost < b.cost)
                    {
                        best = Some(c);
                    }
                }
            }
            if best.is_some() {
                return best;
            }
        }
        Some(direct)
    }

    /// Replaces the station with the id of `s`; its tracks follow.
    pub fn set_station(&mut self, s: Station) {
        let id = s.id;
        if let Some(old) = self.stations.iter_mut().find(|o| o.id == id) {
            *old = s;
        }
        for i in 0..self.tracks.len() {
            if !touches(&self.tracks[i], id) || self.tracks[i].points.is_empty() {
                continue;
            }
            let mut t = self.tracks[i].clone();
            if t.a.is_some_and(|s| s.0 == id) {
                self.relax(&mut t, 0);
            }
            if t.b.is_some_and(|s| s.0 == id) {
                let last = t.points.len() - 1;
                self.relax(&mut t, last);
            }
            self.tracks[i] = t;
        }
    }

    /// Takes a station out. Tracks on both sides of it become one if that keeps all rules, else
    /// they go as well.
    pub fn remove_station(&mut self, id: u32, site: &Site) {
        let Some(at) = self.stations.iter().position(|s| s.id == id) else {
            return;
        };
        let hall = self.stations.remove(at);
        let of = |fwd: bool| {
            let side = Some((id, fwd));
            self.tracks.iter().find(|t| t.a == side || t.b == side)
        };
        let ends = (of(false).cloned(), of(true).cloned());
        self.tracks.retain(|t| !touches(t, id));
        let (Some(mut first), Some(mut second)) = ends else {
            return;
        };
        if first.id == second.id {
            return;
        }
        if first.a.is_some_and(|s| s.0 == id) {
            first.turn_around();
        }
        if second.b.is_some_and(|s| s.0 == id) {
            second.turn_around();
        }
        let id = first.id;
        let mut middle = Point::at([hall.x, hall.z]);
        middle.node.h = hall.h;
        for keep in [true, false] {
            let mut t = first.clone();
            (t.id, t.b) = (id, second.b);
            if keep {
                t.points.push(middle);
            }
            t.points.extend(second.points.iter().copied());
            let near = first.points.len();
            for i in near.saturating_sub(1)..(near + 2).min(t.points.len()) {
                self.relax(&mut t, i);
            }
            if t.nodes_count() >= 2 && bad_track(self, &t, site) <= 0.0 {
                self.tracks.push(t);
                return;
            }
        }
    }
}
