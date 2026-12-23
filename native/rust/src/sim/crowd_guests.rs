//! Keeps open venues around the player supplied with guests: which groups and queues in
//! front are short of people, and how somebody from the reserve becomes a guest there. Out
//! of sight they simply stand there already; in sight they step out of the door (groups) or
//! come walking from further off (queue), so nobody pops up.

use super::crowd::Crowd;
use super::crowd_places::{Kind, Pose};
use super::crowd_trip::Trip;
use super::crowd_venue::{already_there, guests};
use super::crowd_visits::{self, Phase};

/// The room of a venue belongs to the group in front of it within this distance (m).
const SAME_VENUE: f32 = 8.0;
/// A venue missing fewer people than this is fine.
const SHORT: f32 = 0.7;
/// Whoever is on the way counts within this distance (m) of the venue: those for a queue
/// start from the ring around the player.
const TO_QUEUE: f32 = 200.0;
const TO_GROUP: f32 = 50.0;
/// Whoever leaves another place within this time (s) counts as on the way.
const SOON: f32 = 5.0;
/// Time (s) until those behind the door step out.
const STEP_OUT: (f64, f64) = (0.5, 4.0);

impl Crowd {
    /// Groups and queues in front of venues within `radius` of `at` that are short of
    /// people, the nearest first.
    pub fn short_venues(&self, at: [f32; 2], radius: f32) -> Vec<usize> {
        let d = |k: usize| {
            let s = self.places.list[k].spot;
            (s[0] - at[0]).hypot(s[1] - at[1])
        };
        let mut out: Vec<usize> = self
            .places
            .near(at, radius)
            .filter(|&k| {
                let wanted = guests(&self.places, k);
                wanted > 0.0 && wanted - self.in_front(k) as f32 >= SHORT && self.steps_in(k)
            })
            .collect();
        out.sort_unstable_by(|&a, &b| d(a).total_cmp(&d(b)).then(a.cmp(&b)));
        out
    }

    /// Whether one gets from the sidewalk node of `k` to it without walking over a road.
    fn steps_in(&self, k: usize) -> bool {
        let p = &self.places.list[k];
        let y = self.walkers.first().map_or(0.0, |w| w.ground_y as f32);
        let node = self.graph.nodes.get(p.node as usize);
        node.is_some_and(|&n| !self.places.roads.blocked(n, p.spot, y))
    }

    /// People in front of `k` or on their way there, companions included.
    fn in_front(&self, k: usize) -> usize {
        let (club, at) = (
            self.places.list[k].kind == Kind::Club,
            self.places.list[k].spot,
        );
        self.walkers
            .iter()
            .enumerate()
            .filter(|(_, w)| !w.parked && w.follow.is_none())
            .filter(|(i, w)| {
                let reach = if club { TO_QUEUE } else { TO_GROUP };
                // Far off people sleep: whoever is bound for it there won't come soon.
                let far = (w.pos[0] - at[0]).hypot(w.pos[1] - at[1]) > reach;
                let next = !far && w.trip.as_ref().is_some_and(|t| bound_for(t, k));
                match w.visit.as_ref() {
                    Some(v) if v.place == k => !club || self.places.list[k].line.contains(i),
                    // Still busy somewhere else, or about to come from there.
                    Some(v) => next && v.left < SOON,
                    None => next,
                }
            })
            .map(|(_, w)| w.party as usize)
            .sum()
    }

    /// Makes person `i` (with companions) a guest in front of `k`. `seen`: the player sees
    /// the place; those for a queue then start at node `from`, out of sight.
    pub fn bring_guest(&mut self, i: usize, k: usize, from: i32, seen: bool) -> bool {
        let Some(place) = self.places.list.get(k) else {
            return false;
        };
        let (club, node) = (place.kind == Kind::Club, place.node);
        let party = self.walkers.get(i).map_or(0, |w| w.party);
        let fits = if club {
            !place.queue_full()
        } else {
            super::crowd_night::room(self, k, party)
        };
        if !fits || !self.relocate(i, if club && seen { from } else { node }) {
            return false;
        }
        self.set_parked(i, false);
        match (seen, club) {
            (true, true) => {
                super::crowd_trip::emerge(self, i, from);
                self.walkers[i].trip = Some(Trip {
                    legs: vec![k],
                    at: false,
                });
                true
            }
            (true, false) => self.step_out(i, k),
            (false, _) => self.stand_there(i, k, club),
        }
    }

    /// Out of sight: in the group or the queue for a while already.
    fn stand_there(&mut self, i: usize, k: usize, club: bool) -> bool {
        if !crowd_visits::book(self, i, k, false) {
            return false;
        }
        let part = self.rng.randf() as f32;
        let w = &mut self.walkers[i];
        if let Some(v) = w.visit.as_mut() {
            v.phase = Phase::Stay;
            v.left *= 0.3 + 0.7 * part;
            w.pos = v.spot;
            w.moving = false;
        }
        if club {
            already_there(self, i, k, true);
        }
        true
    }

    /// In sight: behind the door of the venue, about to step out and join the group.
    fn step_out(&mut self, i: usize, door: usize) -> bool {
        let at = self.places.list[door].spot;
        let room = (self.places.near(at, SAME_VENUE))
            .filter(|&o| matches!(self.places.list[o].kind, Kind::Bar | Kind::Club))
            .min();
        let Some(room) = room else {
            return false;
        };
        if !crowd_visits::book(self, i, room, true) {
            return false;
        }
        already_there(self, i, room, false);
        let left = self.rng.randf_range(STEP_OUT.0, STEP_OUT.1) as f32;
        let w = &mut self.walkers[i];
        if let Some(v) = w.visit.as_mut() {
            v.left = left;
            v.pose = Pose::Inside;
        }
        w.moving = false;
        w.trip = Some(Trip {
            legs: vec![door, room],
            at: true,
        });
        true
    }
}

/// Whether `k` is the next stop, or the one after the place somebody is at right now.
fn bound_for(t: &Trip, k: usize) -> bool {
    let mut next = t.legs.iter().rev().skip(t.at as usize);
    next.next() == Some(&k)
}

#[cfg(test)]
mod tests {
    use super::super::crowd_testcity::{city, tick_lights};
    use super::*;

    /// Fills everything short of people around the club from the people beyond it.
    fn fill(c: &mut Crowd, at: [f32; 2], seen: bool) {
        for k in c.short_venues(at, 60.0) {
            for i in 0..c.walkers.len() {
                if c.walkers[i].visit.is_none()
                    && c.walkers[i].follow.is_none()
                    && c.bring_guest(i, k, 0, seen)
                {
                    break;
                }
            }
        }
    }

    fn club(c: &Crowd) -> (usize, [f32; 2]) {
        let k = (c.places.list.iter()).position(|p| p.kind == Kind::Club);
        let k = k.unwrap();
        (k, c.places.list[k].spot)
    }

    #[test]
    fn out_of_sight_the_guests_are_there_at_once() {
        let mut c = city(120, 23.5, 4);
        let (k, at) = club(&c);
        for _ in 0..6 {
            fill(&mut c, at, false);
        }
        assert!(c.places.list[k].line.len() >= 2, "no queue");
        assert!(c.short_venues(at, 10.0).is_empty(), "still short");
        c.places.set_hours(12.0, &c.graph);
        assert!(c.short_venues(at, 60.0).is_empty(), "quiet by day");
    }

    /// In sight nobody stands there from one moment to the next, but soon they do.
    #[test]
    fn in_sight_they_step_out_of_the_door() {
        let mut c = city(120, 23.5, 4);
        let (_, at) = club(&c);
        let doors: Vec<usize> = (c.places.near(at, SAME_VENUE))
            .filter(|&k| c.places.list[k].kind == Kind::PubDoor)
            .collect();
        let out = |c: &Crowd| {
            let there = |w: &&super::super::crowd_person::Walker| {
                let v = w.visit.as_ref().filter(|v| v.phase == Phase::Stay);
                v.is_some_and(|v| doors.contains(&v.place))
            };
            c.walkers.iter().filter(there).count()
        };
        let before = out(&c);
        fill(&mut c, at, true);
        assert_eq!(out(&c), before, "somebody popped up");
        for _ in 0..300 {
            tick_lights(&mut c, 0.1);
            c.step(0.1, &[]);
        }
        assert!(out(&c) >= 2, "nobody stepped out");
    }
}
