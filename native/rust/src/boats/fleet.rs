//! The boats of a map on the server: where they lie, who drives which one, and that an
//! abandoned one finds its way back to its berth.

use super::{HALF, REACH, V2, bow, distance};
use crate::sim::traffic_wreck::overlap_sized;
use crate::water::query::Scene;

/// Most boats on a map.
pub const MOST: usize = 64;
/// The reported place of a player lags behind (m).
const SLACK: f32 = 2.5;
/// An unused boat away from its berth goes back after this long (s), unless somebody is this
/// close (m); after the second time it goes back anyway.
pub const RETURN_AFTER: f64 = 180.0;
pub const RETURN_AT_LAST: f64 = 900.0;
const WATCHED: f32 = 40.0;
/// Least water (m) under a reported boat, and the level step (m) between two reports that means
/// it went over a waterfall.
const SHALLOW: f32 = 0.3;
const FALL: f32 = 0.6;

pub const GONE: &str = "Dieses Boot gibt es nicht";
pub const TAKEN: &str = "Das Boot ist besetzt";
pub const FAR: &str = "Das Boot ist zu weit weg";
pub const BUSY: &str = "Du fährst schon ein Boot";
pub const NOT_YOURS: &str = "Du fährst kein Boot";
pub const NO_WATER: &str = "Dort ist kein Wasser für ein Boot";
pub const BLOCKED: &str = "Dort liegt ein anderes Boot";

#[derive(Clone, Debug, PartialEq)]
pub struct Boat {
    pub home: [f32; 3],
    pub at: V2,
    pub yaw: f32,
    /// Player id; empty = free.
    pub driver: String,
    /// When it was left (s).
    pub left: f64,
}

impl Boat {
    fn away(&self) -> bool {
        let d = [self.at[0] - self.home[0], self.at[1] - self.home[1]];
        d[0].hypot(d[1]) > 0.5 || (self.yaw - self.home[2]).abs() > 0.1
    }
}

#[derive(Default)]
pub struct Fleet {
    pub boats: Vec<Boat>,
}

impl Fleet {
    /// New boats at `berths` (x, z, yaw).
    pub fn moor(&mut self, berths: &[[f32; 3]]) {
        self.boats = berths
            .iter()
            .take(MOST)
            .map(|b| Boat {
                home: *b,
                at: [b[0], b[1]],
                yaw: b[2],
                driver: String::new(),
                left: 0.0,
            })
            .collect();
    }

    /// Number of the boat `player` drives.
    pub fn driven_by(&self, player: &str) -> Option<usize> {
        self.boats
            .iter()
            .position(|b| !player.is_empty() && b.driver == player)
    }

    /// `player`, standing at `from`, takes the helm of boat `nr`.
    pub fn board(&mut self, player: &str, nr: usize, from: V2) -> Result<(), &'static str> {
        if self.driven_by(player).is_some() {
            return Err(BUSY);
        }
        let b = self.boats.get_mut(nr).ok_or(GONE)?;
        if !b.driver.is_empty() {
            return Err(TAKEN);
        }
        if distance(b.at, b.yaw, from) > REACH + SLACK {
            return Err(FAR);
        }
        b.driver = player.into();
        Ok(())
    }

    /// May `player` report their boat at `at`? Only on water deep enough, reached over water,
    /// not over a waterfall and not inside another boat.
    pub fn check(&self, water: &Scene, player: &str, at: V2, yaw: f32) -> Result<(), &'static str> {
        let nr = self.driven_by(player).ok_or(NOT_YOURS)?;
        let from = self.boats[nr].at;
        if !floats(water, from, at, yaw) {
            return Err(NO_WATER);
        }
        // A little overlap is only the delay of the other one's report.
        let small = HALF.map(|h| h * 0.6);
        let hit = self.boats.iter().enumerate().any(|(i, b)| {
            i != nr
                && b.driver.is_empty()
                && overlap_sized(at, yaw, small, b.at, b.yaw, small).is_some()
        });
        if hit {
            return Err(BLOCKED);
        }
        Ok(())
    }

    /// The boat of `player` is at `at` now ([`Self::check`] said yes).
    pub fn put(&mut self, player: &str, at: V2, yaw: f32) {
        if let Some(nr) = self.driven_by(player) {
            (self.boats[nr].at, self.boats[nr].yaw) = (at, yaw);
        }
    }

    /// `player` got out or is gone: the boat stays where it is.
    pub fn leave(&mut self, player: &str, now: f64) -> bool {
        let Some(nr) = self.driven_by(player) else {
            return false;
        };
        self.boats[nr].driver.clear();
        self.boats[nr].left = now;
        true
    }

    /// Sends boats back that nobody used for a while; `people`: where the players are.
    /// true if one moved.
    pub fn tick(&mut self, now: f64, people: &[V2]) -> bool {
        let mut moved = false;
        for i in 0..self.boats.len() {
            let b = &self.boats[i];
            let idle = now - b.left;
            if !b.driver.is_empty() || !b.away() || idle < RETURN_AFTER {
                continue;
            }
            let home = b.home;
            let seen = people.iter().any(|p| {
                let near = |q: V2| (p[0] - q[0]).hypot(p[1] - q[1]) < WATCHED;
                near(b.at) || near([home[0], home[1]])
            });
            let full = self.boats.iter().enumerate().any(|(k, o)| {
                let berth = [home[0], home[1]];
                k != i && overlap_sized(berth, home[2], HALF, o.at, o.yaw, HALF).is_some()
            });
            if full || seen && idle < RETURN_AT_LAST {
                continue;
            }
            let b = &mut self.boats[i];
            (b.at, b.yaw) = ([home[0], home[1]], home[2]);
            moved = true;
        }
        moved
    }
}

/// Water under bow, middle and stern at `at`, and all the way from `from` without a fall.
fn floats(water: &Scene, from: V2, at: V2, yaw: f32) -> bool {
    let f = bow(yaw);
    let deep = |p: V2| {
        let s = water.sample(p[0], p[1]);
        s.wet() && s.depth() >= SHALLOW
    };
    let ends = [-0.8, 0.0, 0.8].map(|k| [at[0] + f[0] * HALF[1] * k, at[1] + f[1] * HALF[1] * k]);
    if !ends.into_iter().all(deep) {
        return false;
    }
    let way = (at[0] - from[0]).hypot(at[1] - from[1]);
    let n = (way / 2.0).ceil().clamp(1.0, 64.0) as usize;
    let on = |i: usize| {
        let t = i as f32 / n as f32;
        [
            from[0] + (at[0] - from[0]) * t,
            from[1] + (at[1] - from[1]) * t,
        ]
    };
    (1..=n).all(|i| {
        let (a, b) = (on(i - 1), on(i));
        let (a, b) = (water.sample(a[0], a[1]), water.sample(b[0], b[1]));
        b.wet() && b.depth() >= SHALLOW && (!a.wet() || (a.level - b.level).abs() < FALL)
    })
}
