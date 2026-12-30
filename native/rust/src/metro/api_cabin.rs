//! Seats, windows, screens and the way between the cars for GDScript.

use super::api_map::MetroMapNative;
use super::board::board;
use super::cabin::{Cabins, Car, Thing};
use super::gangway::cross;
use godot::prelude::*;

const SEAT: i64 = 1;
const SASH: i64 = 2;

fn thing(kind: i64, i: i64) -> Option<Thing> {
    let i = u8::try_from(i).ok()?;
    match kind {
        SEAT => Some(Thing::Seat(i)),
        SASH => Some(Thing::Sash(i)),
        _ => None,
    }
}

fn car(n: i64, cars: i64) -> Car {
    let cars = cars.clamp(1, 64) as u32;
    Car {
        n: n.clamp(0, i64::from(cars) - 1) as u32,
        cars,
    }
}

fn flat(p: Vector3) -> [f64; 2] {
    [f64::from(p.x), f64::from(p.z)]
}

fn pair(line: i64, train: i64) -> (u32, u32) {
    (line.max(0) as u32, train.max(0) as u32)
}

#[godot_api(secondary)]
impl MetroMapNative {
    /// Where somebody at `local` in car `car` of train `i` is after a step towards the
    /// neighbour: car and place in it (x, y, z).
    #[func]
    fn cross(&self, i: i64, car: i64, time: f64, local: Vector3) -> PackedFloat64Array {
        let Some(t) = &self.times else {
            return PackedFloat64Array::new();
        };
        let q = t.train(i.max(0) as usize, time);
        let n = car.clamp(0, i64::from(t.cars()) - 1) as u32;
        let l = [local.x, local.y, local.z].map(f64::from);
        let (m, [x, y, z]) = cross(t, &q, n, l);
        PackedFloat64Array::from([f64::from(m), x, y, z])
    }

    /// Screens of train `i` of line `id`: place of the stop below, 1 if it stands there, 1 if
    /// it arrives soon, side of the doors as it runs (1 right, -1 left), picture of the
    /// ceiling, then all stations in the order it calls at them.
    #[func]
    fn board(&self, id: u32, i: i64, time: f64) -> PackedInt32Array {
        let line = self.doc.services.iter().find(|s| s.id == id);
        let (Some(t), Some(s)) = (&self.times, line) else {
            return PackedInt32Array::new();
        };
        let b = board(t, s, i.max(0) as usize, time);
        let head = [
            b.at as i32,
            i32::from(b.standing),
            i32::from(b.soon),
            b.exit as i32,
            b.mood as i32,
        ];
        let stops = b.stops.iter().map(|s| *s as i32);
        head.into_iter().chain(stops).collect()
    }
}

/// Seats and windows of all trains, kept by the server.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct MetroCabins {
    all: Cabins,
}

#[godot_api]
impl MetroCabins {
    /// What the use key does at `at` in car `n` of `cars`: kind (1 seat, 2 window) and number;
    /// empty for nothing. `taken` are the seats of others there.
    #[func]
    fn usable(
        n: i64,
        cars: i64,
        at: Vector3,
        taken: PackedInt32Array,
        seated: bool,
    ) -> PackedInt32Array {
        let taken: Vec<u8> = taken.as_slice().iter().map(|i| *i as u8).collect();
        match car(n, cars).usable(flat(at), &taken, seated) {
            Some(Thing::Seat(i)) => PackedInt32Array::from([SEAT as i32, i32::from(i)]),
            Some(Thing::Sash(i)) => PackedInt32Array::from([SASH as i32, i32::from(i)]),
            None => PackedInt32Array::new(),
        }
    }

    /// Place of the hips on seat `i` of car `n` (x, z), empty without such a seat.
    #[func]
    fn seat(n: i64, cars: i64, i: i64) -> PackedFloat64Array {
        let at = u8::try_from(i).ok().and_then(|i| car(n, cars).seat(i));
        at.map_or_else(PackedFloat64Array::new, PackedFloat64Array::from)
    }

    /// Player `who` at `at` uses seat (1) or window (2) `i`; "" or why not.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn use_it(
        &mut self,
        who: GString,
        line: i64,
        train: i64,
        n: i64,
        cars: i64,
        at: Vector3,
        kind: i64,
        i: i64,
    ) -> GString {
        let Some(thing) = thing(kind, i) else {
            return GString::from("Das gibt es hier nicht");
        };
        let (who, train) = (who.to_string(), pair(line, train));
        let done = self.all.use_it(&who, train, car(n, cars), flat(at), thing);
        done.map_or_else(GString::from, |()| GString::new())
    }

    #[func]
    fn leave(&mut self, who: GString) {
        self.all.leave(&who.to_string());
    }

    /// Everybody sitting in a train.
    #[func]
    fn sitting(&self) -> PackedStringArray {
        self.all.sitting().map(GString::from).collect()
    }

    /// `who` is at `at` in car `n` now; frees the seat if that is not where they sat.
    #[func]
    fn settle(&mut self, who: GString, line: i64, train: i64, n: i64, cars: i64, at: Vector3) {
        let here = (pair(line, train), car(n, cars), flat(at));
        self.all.settle(&who.to_string(), Some(here));
    }

    /// Trains that changed since the last call, or all with something to tell: line and
    /// number each.
    #[func]
    fn trains(&mut self, all: bool) -> PackedInt32Array {
        let list = if all {
            self.all.known()
        } else {
            self.all.take_changed()
        };
        list.iter().flat_map(|t| [t.0 as i32, t.1 as i32]).collect()
    }

    /// Open windows of a train: car and mask each.
    #[func]
    fn windows(&self, line: i64, train: i64) -> PackedInt32Array {
        let all = self.all.windows(pair(line, train));
        all.iter()
            .flat_map(|(n, m)| [*n as i32, i32::from(*m)])
            .collect()
    }

    /// Who sits in a train: [car, seat, player] each.
    #[func]
    fn people(&self, line: i64, train: i64) -> Array<VarArray> {
        let all = self.all.people(pair(line, train));
        all.iter()
            .map(|(n, i, who)| varray![*n as i64, i64::from(*i), &GString::from(*who)])
            .collect()
    }
}
