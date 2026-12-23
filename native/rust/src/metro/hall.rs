//! Placing stations: on a street, on an existing track (which it splits) or anywhere. A
//! new station connects itself to the nearest open station side.

use super::edit::Edit;
use super::line::{FLAT, Line, bad_track};
use super::net::{MIN_PIECE, Net, STATION_HALF, Side, Station, Track};
use super::shift::touches;
use super::snap::{Kind, Shape, Target, snap};
use crate::alignment::fit::wrap;
use std::f64::consts::PI;

/// Longest automatic connection in m.
const FAR: f64 = 600.0;
/// Shortest automatic connection in m.
const NEAR: f64 = 24.0;

/// Share of the way from the curve to the chord for a station in a bend.
const INWARDS: f64 = 0.6;
/// Rounds in which the points beside a new station settle.
const SETTLE: usize = 4;

pub struct Wish {
    pub len: f64,
    /// Heading used away from streets and tracks (rad).
    pub h: f64,
    /// Connect to the nearest station.
    pub link: bool,
    /// No snapping.
    pub free: bool,
}

impl Edit {
    /// Shows a new station at pointer `p`.
    pub fn hall_to(&mut self, p: [f64; 2], radius: f64, wish: &Wish) {
        let mut net = self.net.clone();
        let id = net.new_id();
        let mut s = Station {
            id,
            x: p[0],
            z: p[1],
            h: wish.h,
            y: FLAT,
            len: wish.len,
        };
        self.hit.target = None;
        self.hit.grip = None;
        self.blocked = false;
        if !wish.free && self.on_track(&mut net, &mut s, p, radius) {
            self.shown = net;
            return;
        }
        let mut lines = self.street_lines();
        lines.retain(|_| !wish.free);
        self.hit = snap(self.way, p, &lines, radius, self.hit.target);
        if let Some(t) = lines
            .iter()
            .min_by(|a, b| far(a, p).total_cmp(&far(b, p)))
            .filter(|t| far(t, p) < radius)
        {
            s.h = along(t, wish.h);
        }
        let bad = |q: [f64; 2]| {
            let s = Station {
                x: q[0],
                z: q[1],
                ..s.clone()
            };
            apart(&net, &s, None)
        };
        let to = self.guide.to(self.hit.pos, &bad).unwrap_or(self.hit.pos);
        self.hit.pos = to;
        (s.x, s.z) = (to[0], to[1]);
        net.stations.push(s);
        if wish.link {
            self.link(&mut net, id);
        }
        self.shown = net;
    }

    pub fn hall_click(&mut self) {
        let net = self.shown.clone();
        self.commit(net);
    }

    /// Puts `s` onto the track under the pointer and splits it there.
    fn on_track(&mut self, net: &mut Net, s: &mut Station, p: [f64; 2], radius: f64) -> bool {
        let mut best: Option<(f64, usize, Line, f64)> = None;
        for (i, t) in net.tracks.iter().enumerate() {
            let line = Line::new(net, t, &self.obstacles);
            if let Some((_, at, d)) = line.nearest(p)
                && d < radius
                && best.as_ref().is_none_or(|b| d < b.0)
            {
                best = Some((d, i, line, at.s));
            }
        }
        let Some((_, i, line, at)) = best else {
            return false;
        };
        // Nearest place along the track where the station and both halves are allowed. Only if
        // nothing fits, points beside the station give way.
        for try_ in tries() {
            if let Some(n) = self.split(net, i, &line, at, &try_, s) {
                *net = n;
                self.guide.led = try_.along != 0.0;
                if let Some(s) = net.stations.last() {
                    self.hit.pos = [s.x, s.z];
                }
                return true;
            }
        }
        self.blocked = true;
        true
    }

    /// Splits track `i` near distance `at` as `try_` says.
    fn split(
        &self,
        net: &Net,
        i: usize,
        line: &Line,
        at: f64,
        try_: &Try,
        s: &Station,
    ) -> Option<Net> {
        let (half, at) = (s.len * 0.5, at + try_.along);
        if at < half + MIN_PIECE || at > line.length() - half - MIN_PIECE {
            return None;
        }
        let node = line.point(at)?;
        // In a bend the straight station moves inwards, so both tracks leave it gently.
        let (a, b) = (line.point(at - half)?, line.point(at + half)?);
        let inwards = |c: f64, a: f64, b: f64| c + INWARDS * (0.5 * (a + b) - c);
        let old_id = net.tracks[i].id;
        let hall = Station {
            x: inwards(node.x, a.x, b.x),
            z: inwards(node.z, a.z, b.z),
            h: wrap(node.h + try_.turn),
            y: line.profile.at(at),
            ..s.clone()
        };
        if apart(net, &hall, Some(old_id)) > 0.0 {
            return None;
        }
        let mut out = net.clone();
        let old = out.tracks.remove(i);
        let shift = usize::from(old.a.is_some());
        let part = |keep: &dyn Fn(f64) -> bool| {
            let all = old.points.iter().enumerate();
            all.filter(|(j, _)| keep(line.at[j + shift]))
                .map(|(_, p)| *p)
                .collect::<Vec<_>>()
        };
        let mut first = Track {
            id: old.id,
            a: old.a,
            b: Some((hall.id, false)),
            points: part(&|v| v < at - half - try_.clear),
        };
        let mut second = Track {
            id: out.new_id(),
            a: Some((hall.id, true)),
            b: old.b,
            points: part(&|v| v > at + half + try_.clear),
        };
        out.stations.push(hall);
        // The two nearest points on each side settle with the station, the rest stays.
        let n = first.points.len();
        for _ in 0..SETTLE {
            for k in 1..=2 {
                if k <= n {
                    out.relax(&mut first, n - k);
                }
                if k <= second.points.len() {
                    out.relax(&mut second, k - 1);
                }
            }
        }
        for t in [first, second] {
            if t.nodes_count() < 2 || bad_track(&out, &t, &self.obstacles) > 0.0 {
                return None;
            }
            out.tracks.push(t);
        }
        Some(out)
    }

    /// Connects station `id` with the calmest possible track to an open side of another one.
    fn link(&self, net: &mut Net, id: u32) {
        let mut best: Option<(f64, Track)> = None;
        for o in net.stations.iter().filter(|s| s.id != id) {
            for (from, to) in [(false, false), (false, true), (true, false), (true, true)] {
                let (a, b): (Side, Side) = ((o.id, from), (id, to));
                if net.taken(a) {
                    continue;
                }
                let t = Track {
                    id: 0,
                    a: Some(a),
                    b: Some(b),
                    points: Vec::new(),
                };
                let n = net.nodes(&t);
                let gap = n[0].dist(n[1].pos());
                if !(NEAR..FAR).contains(&gap) || bad_track(net, &t, &self.obstacles) > 0.0 {
                    continue;
                }
                let line = Line::new(net, &t, &[]);
                let cost = line.length() + 3000.0 / line.radius();
                if best.as_ref().is_none_or(|b| cost < b.0) {
                    best = Some((cost, t));
                }
            }
        }
        if let Some((_, mut t)) = best {
            t.id = net.new_id();
            net.tracks.push(t);
        }
    }
}

/// One attempt to fit a station into a track.
struct Try {
    /// Points closer than this beside the station are dropped.
    clear: f64,
    /// Shift along the track.
    along: f64,
    /// Turn against the direction of the track.
    turn: f64,
}

/// Attempts in order: near and straight first; points give way only if nothing else fits.
fn tries() -> impl Iterator<Item = Try> {
    const ALONG: [f64; 5] = [0.0, 8.0, -8.0, 20.0, -20.0];
    const TURN: [f64; 3] = [0.0, 0.25, -0.25];
    [MIN_PIECE, 45.0, 90.0].into_iter().flat_map(|clear| {
        ALONG
            .into_iter()
            .flat_map(move |along| TURN.into_iter().map(move |turn| Try { clear, along, turn }))
    })
}

/// Overlap of station `s` with other stations and with tracks that do not end at it: 0 or
/// less is fine. Track `skip` is left out.
pub fn apart(net: &Net, s: &Station, skip: Option<u32>) -> f64 {
    let mut v: f64 = -1.0;
    for o in net.stations.iter().filter(|o| o.id != s.id) {
        let reach = (s.len + o.len) * 0.5 + 8.0;
        v = v.max(1.0 - (s.x - o.x).hypot(s.z - o.z) / reach);
    }
    for t in &net.tracks {
        if skip == Some(t.id) || touches(t, s.id) {
            continue;
        }
        let line = Line::new(net, t, &[]);
        for q in (0..line.pieces.len()).flat_map(|i| line.sections(i, 4.0)) {
            let l = s.local([q.x, q.z]);
            let inside = (s.len * 0.5 + 6.0 - l[0].abs()).min(STATION_HALF + 6.0 - l[1].abs());
            v = v.max(inside / 10.0);
        }
    }
    v
}

fn far(t: &Target, p: [f64; 2]) -> f64 {
    let q = t.nearest(p);
    (q[0] - p[0]).hypot(q[1] - p[1])
}

/// Direction of a street line, the one closer to `h`.
fn along(t: &Target, h: f64) -> f64 {
    let Shape::Line(a, b) = t.shape else {
        return h;
    };
    debug_assert_eq!(t.kind, Kind::Street);
    let d = (b[1] - a[1]).atan2(b[0] - a[0]);
    if wrap(d - h).abs() > PI * 0.5 {
        wrap(d + PI)
    } else {
        d
    }
}
