//! Changes to names, stairs and lines that need no pointer, and what the editor can put right
//! by itself.

use super::check::{Finding, Kind};
use super::doc::{Doc, Hall, Service};
use super::site::Site;

/// Places for stairs.
pub const PLACES: [&str; 4] = ["a", "b", "c", "d"];

impl Doc {
    pub fn hall_mut(&mut self, id: u32) -> Option<&mut Hall> {
        self.halls.iter_mut().find(|h| h.station.id == id)
    }

    pub fn line_mut(&mut self, id: u32) -> Option<&mut Service> {
        self.services.iter_mut().find(|l| l.id == id)
    }

    /// Opens or closes the stairs at `place` (0..3) of station `id`.
    pub fn toggle_exit(&mut self, id: u32, place: usize) -> bool {
        let (Some(h), Some(name)) = (self.hall_mut(id), PLACES.get(place)) else {
            return false;
        };
        let n = h.exits.len();
        h.exits.retain(|e| e != name);
        if h.exits.len() == n {
            h.exits.push((*name).into());
            h.exits.sort();
        }
        true
    }

    /// Takes station `stop` into line `id` or out of it. A new stop goes to the end of the line
    /// that has a track to it.
    pub fn toggle_stop(&mut self, id: u32, stop: u32) -> bool {
        let joined = |a: Option<u32>| {
            let ends = |t: &super::doc::Stretch| [t.track.a, t.track.b].map(|s| s.map(|s| s.0));
            a.is_some()
                && self
                    .stretches
                    .iter()
                    .map(ends)
                    .any(|e| e == [a, Some(stop)] || e == [Some(stop), a])
        };
        let line = self.services.iter().find(|l| l.id == id);
        let first = line
            .is_some_and(|l| !joined(l.stops.last().copied()) && joined(l.stops.first().copied()));
        let Some(l) = self.line_mut(id) else {
            return false;
        };
        let n = l.stops.len();
        l.stops.retain(|s| *s != stop);
        if l.stops.len() < n {
            // An empty line would vanish: its last stop stays.
            if l.stops.is_empty() {
                l.stops.push(stop);
                return false;
            }
        } else if first {
            l.stops.insert(0, stop);
        } else {
            l.stops.push(stop);
        }
        let most = self.stops_of(id).map_or(1, |s| self.most_cars(&s));
        if let Some(l) = self.line_mut(id) {
            l.cars = l.cars.min(most);
        }
        true
    }

    fn stops_of(&self, id: u32) -> Option<Vec<u32>> {
        let l = self.services.iter().find(|l| l.id == id);
        l.map(|l| l.stops.clone())
    }

    /// Puts `f` right if that needs no decision; false if it does.
    pub fn mend(&mut self, f: &Finding, site: &Site) -> bool {
        match f.kind {
            Kind::House | Kind::Road | Kind::Water | Kind::NoStairs => {
                let Some(h) = self.hall_mut(f.id) else {
                    return false;
                };
                let auto = site.exits(h);
                let better = auto != h.exits;
                h.exits = auto;
                better
            }
            Kind::LongTrain => {
                let most = self.stops_of(f.id).map(|s| self.most_cars(&s));
                let line = self.line_mut(f.id);
                line.zip(most)
                    .is_some_and(|(l, n)| std::mem::replace(&mut l.cars, n) != n)
            }
            Kind::Headway if f.value > 0.0 => {
                self.line_mut(f.id).map(|l| l.headway = f.value).is_some()
            }
            _ => false,
        }
    }
}

/// The next headway in the direction of `by`, in steps of 15 s between 30 s and 10 min.
pub fn headway_step(now: f64, by: i64) -> f64 {
    const STEP: f64 = 15.0;
    let n = if by > 0 {
        (now / STEP).floor() + 1.0
    } else {
        (now / STEP).ceil() - 1.0
    };
    (n * STEP).clamp(30.0, 600.0)
}
