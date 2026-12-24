//! The subway of a map after building: names, stairs and lines live in the document, the shapes
//! come from the net. New stations get stairs that fit, and lines follow new tracks.

use super::doc::{Doc, Hall, MAX_LINES, Service, Stretch};
use super::line::Line;
use super::net::{Net, Station, Track};
use super::site::Site;
use super::timetable::CAR;

/// Colours of new lines (the neon colours of the game, best readable first).
const COLORS: [&str; 6] = ["22e7ff", "ffe14a", "7cff4f", "ff2fd0", "ff6a2a", "a05cff"];
const HEADWAY: f64 = 120.0;

impl Doc {
    /// This document with the stations and tracks of `net`.
    pub fn merged(&self, net: &Net, site: &Site) -> Self {
        let halls = net.stations.iter().map(|s| {
            let old = self.halls.iter().find(|h| h.station.id == s.id);
            old.map_or_else(|| new_hall(s, site), |h| h.moved(s, site))
        });
        let stretches = net.tracks.iter().map(|t| Stretch {
            track: t.clone(),
            profile: Line::new(net, t, Some(site)).profile.supports(),
        });
        let mut services = self.services.clone();
        for s in &mut services {
            s.stops.retain(|id| net.station(*id).is_some());
        }
        services.retain(|s| !s.stops.is_empty());
        let mut out = Self {
            services,
            halls: halls.collect(),
            stretches: stretches.collect(),
        };
        out.follow(self);
        out
    }

    /// Lets the lines follow what is new since `old`.
    fn follow(&mut self, old: &Self) {
        for s in &mut self.services {
            between(&self.stretches, &mut s.stops);
        }
        let known: Vec<_> = old
            .stretches
            .iter()
            .filter_map(|t| ends(&t.track))
            .collect();
        let is_new = |e: &(u32, u32)| !known.contains(e) && !known.contains(&(e.1, e.0));
        let new: Vec<_> = self
            .stretches
            .iter()
            .filter_map(|t| ends(&t.track))
            .collect();
        for (a, b) in new.into_iter().filter(is_new).collect::<Vec<_>>() {
            self.extend(a, b);
        }
    }

    /// A new track joins `a` and `b`: a line that ends at one of them goes on to the other; if
    /// no line stops at either, a new one starts.
    fn extend(&mut self, a: u32, b: u32) {
        let served = |id: u32| self.services.iter().any(|s| s.stops.contains(&id));
        let (at_a, at_b) = (served(a), served(b));
        if at_a && at_b {
            return;
        }
        if !at_a && !at_b {
            self.start(vec![a, b]);
            return;
        }
        let (old, new) = if at_a { (a, b) } else { (b, a) };
        let ends_here =
            |s: &&mut Service| s.stops.first() == Some(&old) || s.stops.last() == Some(&old);
        if let Some(s) = self.services.iter_mut().find(ends_here) {
            if s.stops.last() == Some(&old) {
                s.stops.push(new);
            } else {
                s.stops.insert(0, new);
            }
        }
    }

    /// Adds a line with the next free name and colour; its id.
    pub fn start(&mut self, stops: Vec<u32>) -> Option<u32> {
        if self.services.len() >= MAX_LINES {
            return None;
        }
        let id = 1 + self.services.iter().map(|s| s.id).max().unwrap_or(0);
        let named = |n: &String| self.services.iter().any(|s| s.name == *n);
        let name = (1..).map(|i| format!("U{i}")).find(|n| !named(n))?;
        let used = |c: &&&str| self.services.iter().filter(|s| s.color == **c).count();
        let color = COLORS.iter().min_by_key(used)?;
        self.services.push(Service {
            id,
            name,
            color: (*color).into(),
            cars: self.most_cars(&stops),
            stops,
            headway: HEADWAY,
            train: "alt".into(),
        });
        Some(id)
    }

    /// Longest train (1 to 4 cars) that fits every platform of `stops`.
    pub fn most_cars(&self, stops: &[u32]) -> u32 {
        let halls = self.halls.iter().filter(|h| stops.contains(&h.station.id));
        let len = halls.map(|h| h.station.len).fold(4.0 * CAR, f64::min);
        ((len / CAR).floor() as u32).clamp(1, 4)
    }
}

pub fn new_hall(s: &Station, site: &Site) -> Hall {
    let mut hall = Hall {
        station: s.clone(),
        name: format!("Bahnhof {}", s.id),
        kind: "flach".into(),
        wall: "fliesen".into(),
        exits: Vec::new(),
    };
    hall.exits = site.exits(&hall);
    hall
}

impl Hall {
    /// This hall with the shape of `s`. Stairs nobody chose by hand are chosen anew.
    pub fn moved(&self, s: &Station, site: &Site) -> Self {
        let mut out = self.clone();
        out.station = s.clone();
        if self.station != *s && self.exits == site.exits(self) {
            out.exits = site.exits(&out);
        }
        out
    }
}

fn ends(t: &Track) -> Option<(u32, u32)> {
    Some((t.a?.0, t.b?.0))
}

/// Puts a station that now lies between two stops without a direct track into the line.
fn between(tracks: &[Stretch], stops: &mut Vec<u32>) {
    let all: Vec<_> = tracks.iter().filter_map(|t| ends(&t.track)).collect();
    let next = |id: u32| {
        let other = move |e: &(u32, u32)| match *e {
            (a, b) if a == id => Some(b),
            (a, b) if b == id => Some(a),
            _ => None,
        };
        all.iter().filter_map(other).collect::<Vec<_>>()
    };
    let mut i = 0;
    while i + 1 < stops.len() {
        let (a, b) = (next(stops[i]), next(stops[i + 1]));
        if !a.contains(&stops[i + 1])
            && let Some(mid) = a.iter().find(|m| b.contains(m) && !stops.contains(m))
        {
            stops.insert(i + 1, *mid);
        }
        i += 1;
    }
}
