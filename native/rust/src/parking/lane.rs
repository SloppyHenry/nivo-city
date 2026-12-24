//! Parked cars, moving barriers and lanes that must stay free.

use super::barrier::{Barrier, Step};
use super::occupancy::Wish;
use super::site::{Gate, Way};
use super::state::{Event, Parking, Seen, Spot, between, half_of};

/// Without a driver a car standing here (m along the lane) is in the way …
const LANE: (f64, f64) = (-10.0, 8.0);
/// … and is moved into a bay after this long (s).
pub const CLEAR_S: f64 = 120.0;
/// Room around a car and a person under the boom (m).
const CAR_ROOM: f64 = 0.5;
const WALKER_ROOM: f64 = 1.0;

impl Parking {
    /// The car was left standing. Returns site and bay if it stands in one that is free.
    pub fn park(
        &mut self,
        car: &str,
        spot: Spot,
        length: f64,
        now: f64,
    ) -> Option<(String, String)> {
        self.occupancy.release(car);
        self.changed = true;
        let near = || self.sites.iter().filter(|s| s.near(spot.at));
        near().next()?;
        let half = half_of(length);
        self.cars.insert(
            car.to_string(),
            Seen {
                at: spot.at,
                y: spot.y,
                half,
            },
        );
        let bay = near().find_map(|s| Some((s, s.bay_at(spot.at, spot.y)?.id.clone())));
        if let Some((site, id)) = bay {
            self.in_the_way.remove(car);
            self.occupancy.occupy(site, &id, car).ok()?;
            return Some((site.key.clone(), id));
        }
        let blocks =
            |g: &Gate| g.on_level(spot.y) && g.along(spot.at).is_some_and(|s| between(s, LANE));
        match near().find(|s| s.gates.iter().any(blocks)) {
            Some(s) => {
                let entry = (s.key.clone(), now);
                self.in_the_way.entry(car.to_string()).or_insert(entry);
            }
            None => {
                self.in_the_way.remove(car);
            }
        }
        None
    }

    /// The car no longer exists (a borrowed one vanished): nothing is due.
    pub fn gone(&mut self, car: &str) {
        self.cars.remove(car);
        self.in_the_way.remove(car);
        self.finish(car);
    }

    /// Moves the barriers and clears the lanes. `walkers` are people on foot.
    pub fn tick(&mut self, dt: f64, now: f64, walkers: &[Spot]) -> Vec<Event> {
        for i in 0..self.sites.len() {
            for g in 0..self.sites[i].gates.len() {
                let gate = &self.sites[i].gates[g];
                let under = self.under(gate, walkers);
                let barrier = &mut self.barriers[i][g];
                let was = barrier.wants_open();
                let step = barrier.step(dt, under);
                self.changed |= was != barrier.wants_open();
                if let Step::GaveUp(car) = step {
                    let entrance = gate.way == Way::In;
                    self.tickets
                        .retain(|t| t.car != car || t.inside || !entrance);
                    self.changed = true;
                }
            }
        }
        self.clear_lanes(now)
    }

    pub(super) fn under(&self, gate: &Gate, walkers: &[Spot]) -> bool {
        let hit = |at: [f64; 2], y: Option<f64>, room: f64| {
            gate.on_level(y) && gate.along(at).is_some_and(|s| s.abs() <= room)
        };
        self.cars
            .values()
            .any(|c| hit(c.at, c.y, c.half + CAR_ROOM))
            || walkers.iter().any(|w| hit(w.at, w.y, WALKER_ROOM))
    }

    pub(super) fn clear_lanes(&mut self, now: f64) -> Vec<Event> {
        let late: Vec<String> = (self.in_the_way.iter())
            .filter(|(_, (_, since))| now - since >= CLEAR_S)
            .map(|(car, _)| car.clone())
            .collect();
        late.iter().filter_map(|car| self.clear(car)).collect()
    }

    pub(super) fn clear(&mut self, car: &str) -> Option<Event> {
        let seen = *self.cars.get(car)?;
        let key = self.in_the_way.get(car)?.0.clone();
        let site = self.sites.iter().find(|s| s.key == key)?;
        let bay = self
            .occupancy
            .nearest_free(site, Wish::default(), seen.at)?
            .clone();
        self.occupancy.occupy(site, &bay.id, car).ok()?;
        let moved = Seen {
            at: bay.at,
            y: Some(bay.floor),
            half: seen.half,
        };
        self.cars.insert(car.to_string(), moved);
        self.in_the_way.remove(car);
        self.changed = true;
        Some(Event::Move {
            car: car.to_string(),
            site: key,
            bay: bay.id,
            at: bay.at,
            yaw: bay.out[0].atan2(bay.out[1]),
        })
    }

    /// Opening of barrier `gate` of a site (0 to 1); closed if there is none.
    pub fn opening(&self, key: &str, gate: usize) -> f64 {
        (self.index(key).ok())
            .and_then(|i| self.barriers[i].get(gate))
            .map_or(0.0, |b| b.open)
    }

    /// Whether the boom of `gate` is in the way.
    pub fn blocks(&self, key: &str, gate: usize) -> bool {
        (self.index(key).ok())
            .and_then(|i| self.barriers[i].get(gate))
            .is_some_and(Barrier::blocks)
    }
}
