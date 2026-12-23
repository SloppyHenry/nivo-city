//! Room the subway takes below the ground.

use super::doc::{Doc, Hall};
use super::line::{Line, Section};
use super::net::STATION_HALF;
use crate::underground::{Kind, Room};

/// Structure around the rail top (bottom, top) in m.
pub const TUNNEL: [f64; 2] = [-0.95, 4.85];
pub const STATION: [f64; 2] = [-0.95, 5.9];
/// Half the width of the tunnel with its walls in m.
pub const TUNNEL_HALF: f64 = 5.0;
/// Outer edge of the stairs beside a station in m.
const STAIRS: f64 = 10.7;
/// Length of one room of a tunnel in m.
const PART: f64 = 8.0;

/// Stations (owner = station id) and tunnels (owner = track id) in the map.
pub fn rooms(doc: &Doc) -> Vec<Room> {
    let net = doc.net();
    let mut out: Vec<Room> = doc.halls.iter().flat_map(hall).collect();
    for t in &doc.stretches {
        let line = Line::stored(&net, &t.track, &t.profile);
        for i in 0..line.pieces.len() {
            let all = line.sections(i, PART);
            out.extend(all.windows(2).map(|w| part(&w[0], &w[1], t.track.id)));
        }
    }
    out
}

fn hall(h: &Hall) -> Vec<Room> {
    let s = &h.station;
    let y = [s.y + STATION[0], s.y + STATION[1]];
    let of = (Kind::MetroStation, s.id);
    let half = [s.len * 0.5, STATION_HALF];
    let mut out = vec![Room::rect([s.x, s.z], s.h, half, y, of)];
    for e in &h.exits {
        let end = if matches!(e.as_str(), "a" | "b") {
            -1.0
        } else {
            1.0
        };
        let side = if matches!(e.as_str(), "a" | "c") {
            -1.0
        } else {
            1.0
        };
        let along = end * (s.len * 0.5 - 8.0);
        let across = side * 0.5 * (STATION_HALF + STAIRS);
        let at = [
            s.x + along * s.h.cos() - across * s.h.sin(),
            s.z + along * s.h.sin() + across * s.h.cos(),
        ];
        let half = [8.0, 0.5 * (STAIRS - STATION_HALF)];
        out.push(Room::rect(at, s.h, half, y, of));
    }
    out
}

fn part(a: &Section, b: &Section, owner: u32) -> Room {
    let (dx, dz) = (b.x - a.x, b.z - a.z);
    Room::rect(
        [0.5 * (a.x + b.x), 0.5 * (a.z + b.z)],
        dz.atan2(dx),
        [0.5 * dx.hypot(dz), TUNNEL_HALF],
        [a.y.min(b.y) + TUNNEL[0], a.y.max(b.y) + TUNNEL[1]],
        (Kind::MetroTunnel, owner),
    )
}
