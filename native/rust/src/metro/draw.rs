//! Drawing a track point by point. Placed points stay; only the newest one still turns
//! softly towards the next, so the curve runs through every point without a kink.

use super::edit::{Draft, Edit};
use super::grow::{connect, extend, guide};
use super::lead::Guide;
use super::line::bad_part;
use super::net::{MIN_PIECE, Point, Track};
use super::snap::{Kind, snap};

/// Share of the pull from which a click connects to an end.
const FIRM: f64 = 0.9;

impl Edit {
    /// Starts a track at the snapped pointer: station, open end or free place. False if the
    /// station has no free side.
    pub fn draw_start(&mut self, p: [f64; 2], radius: f64) -> bool {
        let targets = self.ends(None);
        let hit = snap(self.way, p, &targets, radius, self.hit.target);
        let mut net = self.net.clone();
        let mut track = Track {
            id: 0,
            a: None,
            b: None,
            points: Vec::new(),
        };
        let mut from = None;
        match hit.target.map(|t| (t.kind, t.id)) {
            Some((Kind::StationEnd, id)) => track.a = Some((id / 2, id % 2 == 1)),
            Some((Kind::TrackEnd, id)) => {
                if let Some(i) = net.tracks.iter().position(|t| t.id == id / 2) {
                    track = net.tracks.remove(i);
                    if id % 2 == 0 {
                        track.turn_around();
                    }
                }
            }
            _ => match net.stations.iter().find(|s| s.contains(p, 0.0)) {
                Some(s) if net.taken((s.id, false)) && net.taken((s.id, true)) => return false,
                Some(s) => from = Some(s.id),
                None => {
                    let hit = snap(self.way, p, &self.street_lines(), radius, None);
                    track.points.push(Point::at(hit.pos));
                }
            },
        }
        self.draft = Some(Draft { track, from, net });
        self.guide = Guide::default();
        true
    }

    /// Shows the track up to pointer `p`.
    pub fn draw_to(&mut self, p: [f64; 2], radius: f64, straight: bool, free: bool) {
        let Some(mut d) = self.draft.take() else {
            return;
        };
        self.choose_side(&mut d, p);
        if self.rest_on_last(&d, p) {
            self.draft = Some(d);
            return;
        }
        let mut targets = self.ends(d.track.a);
        targets.extend(guide(&d));
        targets.extend(self.street_lines());
        let r = if free { 0.0 } else { radius };
        self.hit = snap(self.way, p, &targets, r.max(1e-6), self.hit.target);
        let hit = self.hit;
        // The grip stays while the pointer is led, so the direction does not jump either.
        let at = |q: [f64; 2]| extend(&d, q, straight, hit.grip);
        let from = d.track.nodes_count().saturating_sub(3);
        let bad = |q: [f64; 2]| bad_part(&d.net, &at(q), &self.obstacles, from..usize::MAX);
        let to = self.guide.to(hit.pos, &bad).unwrap_or(hit.pos);
        let mut track = at(to);
        self.hit.pos = to;
        if self.guide.led {
            self.hit.target = None;
            self.hit.grip = None;
        }
        let mut net = d.net.clone();
        if track.id == 0 {
            track.id = net.new_id();
        }
        net.tracks.push(track);
        self.shown = net;
        self.draft = Some(d);
    }

    /// Shows the track without a new piece while the pointer is still at its last node.
    fn rest_on_last(&mut self, d: &Draft, p: [f64; 2]) -> bool {
        let nodes = d.net.nodes(&d.track);
        if nodes.last().is_none_or(|n| n.dist(p) >= MIN_PIECE) {
            return false;
        }
        self.shown = d.net.clone();
        if nodes.len() >= 2 {
            self.shown.tracks.push(d.track.clone());
        }
        self.guide = Guide::default();
        self.hit.target = None;
        self.hit.grip = None;
        self.hit.pos = p;
        true
    }

    /// Click while drawing: fixes the shown point; on the last point it ends the track. True
    /// when the track is complete.
    pub fn draw_click(&mut self) -> bool {
        if self
            .draft
            .as_ref()
            .is_some_and(|d| self.shown.tracks.last() == Some(&d.track))
        {
            self.draw_finish();
            return true;
        }
        let Some(d) = &mut self.draft else {
            return false;
        };
        let Some(t) = self.shown.tracks.last() else {
            return false;
        };
        if t.nodes_count() < 2 {
            return false;
        }
        if let Some((target, _)) = self.hit.grip.filter(|g| g.1 > FIRM) {
            let mut net = d.net.clone();
            let t = connect(&mut net, &d.track, target, t.id);
            net.tracks.push(t);
            net.next = net.next.max(self.shown.next);
            self.commit(net);
            return true;
        }
        d.track = Track {
            id: d.track.id,
            ..t.clone()
        };
        // Only the newest point may still turn with the next one.
        d.from = None;
        self.guide = Guide::default();
        false
    }

    /// Ends the track at the last fixed point.
    pub fn draw_finish(&mut self) {
        let Some(d) = self.draft.take() else {
            return;
        };
        let mut net = d.net;
        let mut t = d.track;
        if t.nodes_count() >= 2 {
            if t.id == 0 {
                t.id = net.new_id();
            }
            net.tracks.push(t);
            self.commit(net);
        } else {
            self.rest();
        }
    }

    /// Takes back the last fixed point; false when nothing was left and drawing ended.
    pub fn draw_back(&mut self) -> bool {
        let Some(d) = &mut self.draft else {
            return false;
        };
        if d.track.points.pop().is_none() || d.track.nodes_count() == 0 {
            self.draft = None;
            self.rest();
            return false;
        }
        self.guide = Guide::default();
        true
    }

    /// The side of the start station faces the pointer; it flips only clearly past the middle.
    fn choose_side(&self, d: &mut Draft, p: [f64; 2]) {
        let Some(s) = d.from.and_then(|id| d.net.station(id)) else {
            return;
        };
        let along = s.local(p)[0];
        let ahead = match d.track.a {
            Some((_, true)) => along > -6.0,
            Some((_, false)) => along > 6.0,
            None => along > 0.0,
        };
        let ahead = ahead != d.net.taken((s.id, ahead));
        d.track.a = Some((s.id, ahead));
    }
}
