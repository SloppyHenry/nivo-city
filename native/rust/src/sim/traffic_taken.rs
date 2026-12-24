//! Cars players of a multiplayer server have taken over from the traffic. The first one to ask
//! gets the car, as long as it is there and in reach; it leaves the traffic and keeps its
//! number, under which it comes back once nobody has it any more: on a lane away from
//! everybody, or into its bay ([`super::station_runs`]).

use super::driver::{Driver, Route};
use super::follow::Follow;
use super::stations::{FIRST_ID, dist};
use super::traffic::{SPAWN_TRIES, TrafficSim};

/// The player may be this far (m) from the body: they reach 2.4 m on their screen, which shows
/// the car up to half a second late, while it brakes or pulls away.
pub const REACH: f64 = 12.0;
/// So long (s) nobody has the car before it comes back (they may only have lost the connection).
pub const REST: f32 = 20.0;
/// Nobody may stand this near (m) to where it appears: on a lane, in its bay.
const AWAY: f32 = 80.0;
const BAY_FREE: f32 = 5.0;

/// A car a player has: number and seconds since nobody claims it any more.
#[derive(Clone, Copy, Debug)]
pub struct Taken {
    pub id: i64,
    pub rest: f32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Refusal {
    /// Not in the traffic (any more): somebody else has it.
    Gone,
    TooFar,
}

impl TrafficSim {
    /// A player at `by` (xz) wants car `id`: its index, still to be removed, or why not.
    pub fn take(&mut self, id: i64, by: [f32; 2]) -> Result<usize, Refusal> {
        if self.taken.iter().any(|t| t.id == id) {
            return Err(Refusal::Gone);
        }
        let i = (self.drivers.iter().position(|d| d.id == id)).ok_or(Refusal::Gone)?;
        let far = dist(self.pose(i).at, by) as f64;
        if !far.is_finite() || far > REACH + 0.5 * self.drivers[i].length {
            return Err(Refusal::TooFar);
        }
        self.taken.push(Taken { id, rest: 0.0 });
        Ok(i)
    }

    /// `dt` seconds later players still have the cars `held`; returns the ones due to come back.
    pub fn rest_taken(&mut self, dt: f32, held: &[i64]) -> Vec<i64> {
        for t in &mut self.taken {
            t.rest = if held.contains(&t.id) {
                0.0
            } else {
                t.rest + dt
            };
        }
        let due = self.taken.iter().filter(|t| t.rest >= REST);
        due.map(|t| t.id).collect()
    }

    /// Puts car `id` back into the traffic as the last one, away from `players` (xz); false if
    /// there is no room at the moment or it is there already.
    pub fn bring_back(&mut self, id: i64, players: &[[f32; 2]]) -> bool {
        if self.net.pieces.is_empty() || self.drivers.iter().any(|d| d.id == id) {
            return false;
        }
        let back = match id >= FIRST_ID {
            true => self.back_into_bay(id, players),
            false => self.back_on_lane(id, players),
        };
        if back {
            self.taken.retain(|t| t.id != id);
        }
        back
    }

    fn back_into_bay(&mut self, id: i64, players: &[[f32; 2]]) -> bool {
        let b = (id - FIRST_ID) as usize;
        let Some(bay) = self.stations.bays.get(b) else {
            return false;
        };
        if bay.rule.vehicle.is_empty() || players.iter().any(|&p| dist(p, bay.at) < BAY_FREE) {
            return false;
        }
        super::station_runs::park(self, b);
        true
    }

    fn back_on_lane(&mut self, id: i64, players: &[[f32; 2]]) -> bool {
        let net = self.net.clone();
        for _ in 0..SPAWN_TRIES {
            let lane = self.router.random_lane(&mut self.rng);
            if lane < 0 {
                continue;
            }
            let start = self.rng.randf() * net.pieces[lane as usize].length as f64;
            let c = net.point_at(lane as usize, start);
            if players.iter().any(|&p| dist(p, [c[0], c[2]]) < AWAY) {
                continue;
            }
            let mut r = Route {
                router: &self.router,
                gate: &mut self.gate,
                rng: &mut self.rng,
            };
            let mut d = Driver::setup(id, -1, lane, start, &mut r, &net);
            if self.fits(&d) {
                let mut f = Follow::default();
                f.update(&net, d.position(&net), d.piece, d.next_piece, d.s);
                self.push_car(d, f);
                return true;
            }
            d.release_gate(&mut self.gate);
        }
        false
    }
}

#[cfg(test)]
#[path = "traffic_taken_tests.rs"]
mod tests;
