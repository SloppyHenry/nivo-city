//! Rooms below the ground and whether they leave each other enough earth. No Godot types.

use super::shape::{Outline, gap};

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
    pub fn from(v: i64) -> Option<Self> {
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
