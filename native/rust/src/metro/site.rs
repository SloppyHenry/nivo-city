//! What surrounds the subway: ground, streets, water, houses and other rooms below. Editor and
//! map server fill it from the map; every rule about the surroundings asks here.

use super::edit::Street;
use super::line::FLAT;
use super::net::Station;
use crate::map_check::input::House;
use crate::map_check::water::Water;
use crate::street_kind::classify::{BRIDGE, Sample, TUNNEL, kind_of};
use crate::underground::{Kind, Outline, Room, Rooms};
use crate::water::bed;
use std::collections::HashMap;

/// Rail top below the surface that every track keeps at least (m). Flat stations lie 0.25 m
/// deeper, so a slightly sloping street does not press on the tunnels beside them.
const KEEP: f64 = FLAT + 0.25;
/// Longest piece of a street that counts as one (m).
const PIECE: f32 = 8.0;
/// Grid of the index over the street pieces (m).
const CELL: f64 = 32.0;
/// Inner height of a road tunnel with its slabs, and wall beside the roadway (m).
const ROAD_TUNNEL: [f64; 2] = [-1.0, 6.5];
const ROAD_WALL: f64 = 1.0;
/// A street with its heights as the game builds it.
pub struct Road {
    /// x, height, z
    pub line: Vec<[f32; 3]>,
    /// Half width of the roadway, and with its sidewalks.
    pub half: f32,
    pub band: f32,
    /// Built as (`classify`): 0 = automatic, bridge or tunnel.
    pub forced: u8,
    /// Vehicles drive here (not a footpath).
    pub driven: bool,
    /// Stations may snap to it.
    pub main: bool,
}

pub(super) struct Piece {
    a: [f64; 3],
    b: [f64; 3],
    pub half: f64,
    band: f64,
    pub driven: bool,
}

#[derive(Default)]
pub struct Site {
    water: Water,
    pieces: Vec<Piece>,
    cells: HashMap<(i32, i32), Vec<u32>>,
    pub(super) houses: Vec<Outline>,
    /// Axes stations and tracks snap to.
    pub axes: Vec<Street>,
    /// Road tunnels, garages and whatever else lies below.
    pub others: Rooms,
    /// Something is not flat at height 0.
    rough: bool,
}

fn cell(x: f64, z: f64) -> (i32, i32) {
    ((x / CELL).floor() as i32, (z / CELL).floor() as i32)
}

impl Site {
    pub fn new(water: Water, roads: &[Road], houses: &[House]) -> Self {
        let rough = !water.rivers.is_empty()
            || water.canal.is_some()
            || water.heights.iter().any(|h| h.abs() > 0.01)
            || water.levels.iter().any(|l| !l.is_nan())
            || roads
                .iter()
                .flat_map(|r| &r.line)
                .any(|p| p[1].abs() > 0.01);
        let outline = |h: &House| {
            let at = [f64::from(h.x), f64::from(h.z)];
            let half = [h.hx, h.hz].map(|v| (f64::from(v) - 0.1).max(0.1));
            Room::rect(at, -f64::from(h.rot), half, [0.0, 1.0], (Kind::Cellar, 0)).outline
        };
        let mut out = Self {
            water,
            houses: houses.iter().map(outline).collect(),
            rough,
            ..Self::default()
        };
        for (i, r) in roads.iter().enumerate() {
            out.add_road(r, i as u32);
        }
        out
    }

    fn add_road(&mut self, r: &Road, owner: u32) {
        for w in r.line.windows(2) {
            let l = (w[1][0] - w[0][0]).hypot(w[1][2] - w[0][2]);
            let n = (l / PIECE).ceil().max(1.0) as usize;
            let at = |i: usize| {
                let t = i as f32 / n as f32;
                [0, 1, 2].map(|k| w[0][k] + (w[1][k] - w[0][k]) * t)
            };
            let mut open = true;
            for i in 0..n {
                open &= self.add_piece(r, at(i), at(i + 1), owner);
            }
            if r.main && open && l > 0.5 {
                let p = |v: [f32; 3]| [f64::from(v[0]), f64::from(v[2])];
                let half = f64::from(r.half);
                let (a, b) = (p(w[0]), p(w[1]));
                self.axes.push(Street { a, b, half });
            }
        }
    }

    /// Adds a short piece of a street; false if it is a tunnel, where no
    /// track can lie below the street.
    fn add_piece(&mut self, r: &Road, a: [f32; 3], b: [f32; 3], owner: u32) -> bool {
        let mid = [0, 1, 2].map(|k| 0.5 * (a[k] + b[k]));
        let level = self.water.level(mid[0], mid[2]);
        let kind = kind_of(
            &Sample {
                s: 0.0,
                road: mid[1],
                ground: self.water.ground(mid[0], mid[2]),
                water: (!level.is_nan()).then_some(level),
            },
            r.forced,
        );
        if kind == BRIDGE {
            return true;
        }
        let (a, b) = (a.map(f64::from), b.map(f64::from));
        let (dx, dz) = (b[0] - a[0], b[2] - a[2]);
        if kind == TUNNEL {
            let at = [0.5 * (a[0] + b[0]), 0.5 * (a[2] + b[2])];
            let half = [0.5 * dx.hypot(dz), f64::from(r.half) + ROAD_WALL];
            let y = [
                a[1].min(b[1]) + ROAD_TUNNEL[0],
                a[1].max(b[1]) + ROAD_TUNNEL[1],
            ];
            let of = (Kind::RoadTunnel, owner);
            self.others
                .all
                .push(Room::rect(at, dz.atan2(dx), half, y, of));
            return false;
        }
        let i = self.pieces.len() as u32;
        let more = f64::from(r.band);
        let lo = cell(a[0].min(b[0]) - more, a[2].min(b[2]) - more);
        let hi = cell(a[0].max(b[0]) + more, a[2].max(b[2]) + more);
        for x in lo.0..=hi.0 {
            for z in lo.1..=hi.1 {
                self.cells.entry((x, z)).or_default().push(i);
            }
        }
        self.pieces.push(Piece {
            a,
            b,
            half: f64::from(r.half),
            band: more,
            driven: r.driven,
        });
        true
    }

    pub(super) fn near(&self, p: [f64; 2]) -> impl Iterator<Item = &Piece> {
        let all = self.cells.get(&cell(p[0], p[1]));
        all.into_iter().flatten().map(|i| &self.pieces[*i as usize])
    }

    /// Height of the surface: the street that lies here, else the ground or the bed of water.
    pub fn surface(&self, x: f64, z: f64) -> f64 {
        if !self.rough {
            return 0.0;
        }
        let mut best: Option<(f64, f64)> = None;
        for q in self.near([x, z]) {
            let (d, y) = q.at([x, z]);
            if d <= q.band && q.beside([x, z]) && best.is_none_or(|b| d < b.0) {
                best = Some((d, y));
            }
        }
        best.map_or_else(|| self.bed(x as f32, z as f32), |b| b.1)
    }

    /// Ground, below water its bed.
    fn bed(&self, x: f32, z: f32) -> f64 {
        let natural = self.water.ground(x, z);
        let mut out = natural;
        for (r, b) in self.water.rivers.iter().zip(&self.water.boxes) {
            if x < b[0] || x > b[2] || z < b[1] || z > b[3] {
                continue;
            }
            if let Some(n) = bed::nearest(r, x, z) {
                out = out.min(bed::profile(natural, n.d, n.half, n.depth, n.level));
            }
        }
        f64::from(out)
    }

    /// Highest rail top a track may have here.
    pub fn ceiling(&self, x: f64, z: f64) -> f64 {
        self.surface(x, z) + KEEP
    }

    pub fn is_rough(&self) -> bool {
        self.rough
    }

    pub fn is_water(&self, x: f64, z: f64) -> bool {
        self.water.is_water(x as f32, z as f32)
    }

    /// Rail top of a flat station: right below the street, evened out over its length.
    pub fn rail(&self, s: &Station) -> f64 {
        let y = [s.end(false).pos(), [s.x, s.z], s.end(true).pos()];
        let y = y.map(|p| self.surface(p[0], p[1]));
        let (lo, hi) = (y[0].min(y[1]).min(y[2]), y[0].max(y[1]).max(y[2]));
        0.5 * (lo + hi) + FLAT
    }
}

impl Piece {
    /// Distance of `p` and height of the street there.
    pub fn at(&self, p: [f64; 2]) -> (f64, f64) {
        let t = self.share(p).clamp(0.0, 1.0);
        let [x, y, z] = [0, 1, 2].map(|k| self.a[k] + (self.b[k] - self.a[k]) * t);
        ((x - p[0]).hypot(z - p[1]), y)
    }

    /// Whether `p` lies beside this piece and not beyond its ends (a bridge may follow).
    fn beside(&self, p: [f64; 2]) -> bool {
        let over = (self.share(p) - 0.5).abs() - 0.5;
        over * (self.b[0] - self.a[0]).hypot(self.b[2] - self.a[2]) < 1.0
    }

    fn share(&self, p: [f64; 2]) -> f64 {
        let (dx, dz) = (self.b[0] - self.a[0], self.b[2] - self.a[2]);
        let l2 = (dx * dx + dz * dz).max(1e-9);
        ((p[0] - self.a[0]) * dx + (p[1] - self.a[2]) * dz) / l2
    }
}
