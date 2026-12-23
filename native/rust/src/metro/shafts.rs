//! Stairs of the stations: where the pavement opens and where one arrives.

use super::doc::{Doc, Hall};
use super::rooms::STATION;
use std::f64::consts::FRAC_PI_2;

/// Middle of the opening beside the station's axis and before its end in m.
const ACROSS: f64 = 9.4;
const BEFORE_END: f64 = 4.25;
/// Street level above the rail top in m.
pub const STREET: f64 = STATION[1] + 0.05;
const NAMES: [&str; 4] = ["a", "b", "c", "d"];

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Shaft {
    pub station: u32,
    /// Place 0..3 = a..d.
    pub place: usize,
    pub x: f64,
    pub z: f64,
    /// Street level.
    pub y: f64,
    /// `rotation.y` of the stairs; one walks in from their -z side.
    pub turn: f64,
    /// False: the shaft is closed with a slab.
    pub used: bool,
}

pub fn shafts(h: &Hall) -> [Shaft; 4] {
    let s = &h.station;
    [0, 1, 2, 3].map(|i| {
        let end = if i < 2 { -1.0 } else { 1.0 };
        let side = if i % 2 == 0 { -1.0 } else { 1.0 };
        let (along, across) = (end * (0.5 * s.len - BEFORE_END), side * ACROSS);
        let back = if i < 2 { std::f64::consts::PI } else { 0.0 };
        Shaft {
            station: s.id,
            place: i,
            x: s.x + along * s.h.cos() - across * s.h.sin(),
            z: s.z + along * s.h.sin() + across * s.h.cos(),
            y: s.y + STREET,
            turn: -s.h - FRAC_PI_2 + back,
            used: h.exits.iter().any(|e| e == NAMES[i]),
        }
    })
}

/// Stations' ends without a track: x, rail top, z and heading out of the station.
pub fn dead_ends(doc: &Doc) -> Vec<[f64; 4]> {
    let used = |side: (u32, bool)| {
        let t = doc.stretches.iter().map(|t| &t.track);
        t.clone().any(|t| t.a == Some(side) || t.b == Some(side))
    };
    let all = doc.halls.iter().map(|h| &h.station);
    all.flat_map(|s| [(s, false), (s, true)])
        .filter(|(s, end)| !used((s.id, *end)))
        .map(|(s, end)| {
            let n = s.end(end);
            [n.x, s.y, n.z, n.h]
        })
        .collect()
}
