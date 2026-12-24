//! Where stations and their stairs reach the surface: free, or in a roadway, house or water.

use super::doc::Hall;
use super::net::{STATION_HALF, Station};
use super::shafts::{Shaft, shafts};
use super::site::{Piece, Site};
use crate::underground::{Kind, Room};

/// Half the opening of the stairs across and along, room to step out at its open side (m).
const MOUTH: [f64; 2] = [1.3, 3.75];
const STEP_OUT: f64 = 1.5;
/// Overlap with a house or roadway that does not matter yet (m).
const SLACK: f64 = 0.1;

/// What a mouth of the stairs comes up in.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Mouth {
    Free,
    Road,
    House,
    Water,
}

impl Site {
    /// Whether the hall of `s` lies below a house or water.
    pub fn hall(&self, s: &Station) -> Mouth {
        let half = [0.5 * s.len, STATION_HALF - SLACK];
        let y = [0.0, 1.0];
        let own = Room::rect([s.x, s.z], s.h, half, y, (Kind::MetroStation, s.id)).outline;
        if self.houses.iter().any(|h| h.meets(&own)) {
            return Mouth::House;
        }
        let n = (s.len / 8.0).round().max(2.0);
        let wet = (0..=n as i32).any(|i| {
            let along = s.len * (f64::from(i) / n - 0.5);
            [-1.0, 0.0, 1.0].iter().any(|k| {
                let across = k * STATION_HALF;
                let x = s.x + along * s.h.cos() - across * s.h.sin();
                self.is_water(x, s.z + along * s.h.sin() + across * s.h.cos())
            })
        });
        if wet { Mouth::Water } else { Mouth::Free }
    }

    /// Where the stairs of `s` come up.
    pub fn mouth(&self, s: &Shaft) -> Mouth {
        // One walks in from the -z side of the stairs: that end needs room.
        let out = [-s.turn.sin(), -s.turn.cos()];
        let at = [s.x + 0.5 * STEP_OUT * out[0], s.z + 0.5 * STEP_OUT * out[1]];
        let half = [MOUTH[1] + 0.5 * STEP_OUT, MOUTH[0]];
        let y = [0.0, 1.0];
        let of = (Kind::MetroStation, s.station);
        let h = out[1].atan2(out[0]);
        let own = Room::rect(at, h, half, y, of).outline;
        if self.houses.iter().any(|h| h.meets(&own)) {
            return Mouth::House;
        }
        let mut mouth = Mouth::Free;
        for i in -2..=2 {
            for k in [-1.0, 0.0, 1.0] {
                let (a, b) = (half[0] * 0.5 * f64::from(i), half[1] * k);
                let p = [
                    at[0] + a * out[0] - b * out[1],
                    at[1] + a * out[1] + b * out[0],
                ];
                let on = |q: &Piece| q.driven && q.at(p).0 < q.half - SLACK;
                if self.near(p).any(on) {
                    return Mouth::Road;
                }
                if self.is_water(p[0], p[1]) {
                    mouth = Mouth::Water;
                }
            }
        }
        mouth
    }

    /// Places for stairs of a new station. A platform without any keeps both of its places, so
    /// the check can say what is in the way.
    pub fn exits(&self, hall: &Hall) -> Vec<String> {
        let all = shafts(hall);
        let free = all.map(|s| self.mouth(&s) == Mouth::Free);
        let side = |i: usize| free[i % 2] || free[i % 2 + 2];
        let names = ["a", "b", "c", "d"].into_iter().enumerate();
        names
            .filter(|(i, _)| free[*i] || !side(*i))
            .map(|(_, n)| n.to_owned())
            .collect()
    }
}
