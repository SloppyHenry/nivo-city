//! Rooms below the ground: subway, underground garages, road tunnels, cellars and the beds
//! of water. The list is computed from the map, never stored. A new room asks whether it
//! fits; the answer names what is in the way.

mod room;
mod shape;
#[cfg(test)]
mod tests;

use godot::prelude::*;
pub use room::{EARTH, Kind, Room, Rooms};
pub use shape::Outline;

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
