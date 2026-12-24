//! Rooms below the ground: subway, underground garages, road tunnels, cellars and the beds
//! of water. The list is computed from the map, never stored. A new room asks whether it
//! fits; the answer names what is in the way.

mod shape;
#[cfg(test)]
mod tests;

use godot::prelude::*;
use shape::{Outline, gap};

/// Earth that stays between two rooms in m.
pub const EARTH: f64 = 1.0;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    MetroStation = 1,
    MetroTunnel = 2,
    Garage = 3,
    RoadTunnel = 4,
    Cellar = 5,
    Water = 6,
}

impl Kind {
    fn from(v: i64) -> Option<Self> {
        [
            Self::MetroStation,
            Self::MetroTunnel,
            Self::Garage,
            Self::RoadTunnel,
            Self::Cellar,
            Self::Water,
        ]
        .into_iter()
        .find(|k| *k as i64 == v)
    }
}

/// A prism in the ground: outline in the xz plane between two heights.
#[derive(Clone, Debug)]
pub struct Room {
    pub outline: Outline,
    pub bottom: f64,
    pub top: f64,
    pub kind: Kind,
    /// Who built it (id within its kind); one owner may have several rooms.
    pub owner: u32,
}

impl Room {
    /// Rectangle around (x, z): `along` and `across` are half sizes, `h` the heading (rad).
    pub fn rect(at: [f64; 2], h: f64, half: [f64; 2], y: [f64; 2], of: (Kind, u32)) -> Self {
        let (c, s) = (h.cos(), h.sin());
        let corner = |a: f64, b: f64| [at[0] + a * c - b * s, at[1] + a * s + b * c];
        let [a, b] = half;
        let points = vec![corner(-a, -b), corner(a, -b), corner(a, b), corner(-a, b)];
        Self {
            outline: Outline::new(points),
            bottom: y[0],
            top: y[1],
            kind: of.0,
            owner: of.1,
        }
    }

    /// Whether less than `earth` lies between the two rooms.
    pub fn meets(&self, o: &Self, earth: f64) -> bool {
        self.bottom < o.top + earth
            && o.bottom < self.top + earth
            && self.outline.boxes_meet(&o.outline, earth)
            && gap(&self.outline, &o.outline) < earth
    }
}

#[derive(Clone, Debug, Default)]
pub struct Rooms {
    pub all: Vec<Room>,
}

impl Rooms {
    /// Rooms that disturb `new`, nearest list order; `skip` leaves out what belongs to it.
    pub fn in_the_way<'a>(
        &'a self,
        new: &'a Room,
        skip: impl Fn(&Room) -> bool + 'a,
    ) -> impl Iterator<Item = &'a Room> {
        self.all
            .iter()
            .filter(move |r| !skip(r) && r.meets(new, EARTH))
    }

    /// Highest top not above `new.top` at which `new` fits, None if there is none above
    /// `deepest`.
    pub fn free_top(&self, new: &Room, deepest: f64) -> Option<f64> {
        let mut r = new.clone();
        let height = r.top - r.bottom;
        loop {
            let low = self
                .in_the_way(&r, |_| false)
                .map(|o| o.bottom)
                .reduce(f64::min);
            let Some(low) = low else {
                return Some(r.top);
            };
            r.top = low - EARTH;
            r.bottom = r.top - height;
            if r.bottom < deepest {
                return None;
            }
        }
    }
}

/// The list for GDScript. Outlines are polygons in the xz plane.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct UndergroundNative {
    pub rooms: Rooms,
}

fn to_room(outline: &PackedVector2Array, y: Vector2, kind: i64, owner: u32) -> Option<Room> {
    let points: Vec<[f64; 2]> = outline
        .as_slice()
        .iter()
        .map(|p| [f64::from(p.x), f64::from(p.y)])
        .collect();
    (points.len() >= 3 && y.y > y.x).then_some(Room {
        outline: Outline::new(points),
        bottom: f64::from(y.x),
        top: f64::from(y.y),
        kind: Kind::from(kind)?,
        owner,
    })
}

#[godot_api]
impl UndergroundNative {
    #[func]
    fn clear(&mut self) {
        self.rooms.all.clear();
    }

    /// Adds a room between the heights `y` (bottom, top); false if it is not a valid one.
    /// `kind`: 1 subway station, 2 subway tunnel, 3 garage, 4 road tunnel, 5 cellar, 6 water.
    #[func]
    fn add(&mut self, outline: PackedVector2Array, y: Vector2, kind: i64, owner: u32) -> bool {
        let room = to_room(&outline, y, kind, owner);
        let ok = room.is_some();
        self.rooms.all.extend(room);
        ok
    }

    /// Adds all rooms of the subway `json` (key `ubahn` of the map); false if it is broken.
    #[func]
    fn add_metro(&mut self, json: GString) -> bool {
        let Ok(doc) = crate::metro::doc::Doc::parse(&json.to_string()) else {
            return false;
        };
        self.rooms.all.extend(crate::metro::rooms::rooms(&doc));
        true
    }

    /// What disturbs a room of `kind` and `owner` here: kind, owner, bottom, top each, one
    /// entry per owner.
    /// Rooms of the same owner never disturb. Empty = it fits.
    #[func]
    fn in_the_way(
        &self,
        outline: PackedVector2Array,
        y: Vector2,
        kind: i64,
        owner: u32,
    ) -> PackedFloat64Array {
        let Some(new) = to_room(&outline, y, kind, owner) else {
            return PackedFloat64Array::new();
        };
        let mut out: Vec<[f64; 4]> = Vec::new();
        let own = |r: &Room| r.kind == new.kind && r.owner == new.owner;
        for r in self.rooms.in_the_way(&new, own) {
            let of = [r.kind as i32 as f64, f64::from(r.owner)];
            match out.iter_mut().find(|o| o[..2] == of) {
                Some(o) => (o[2], o[3]) = (o[2].min(r.bottom), o[3].max(r.top)),
                None => out.push([of[0], of[1], r.bottom, r.top]),
            }
        }
        PackedFloat64Array::from(out.as_flattened())
    }

    /// Highest top at which the room fits below everything in its way; NAN if there is none
    /// above `deepest`.
    #[func]
    fn free_top(&self, outline: PackedVector2Array, y: Vector2, deepest: f64) -> f64 {
        to_room(&outline, y, Kind::Cellar as i64, 0)
            .and_then(|r| self.rooms.free_top(&r, deepest))
            .unwrap_or(f64::NAN)
    }
}
