//! Cars taken over by players for Godot ([`TrafficSimNative`], see [`super::traffic_taken`]).

use godot::prelude::*;

use super::traffic_node::TrafficSimNative;
use super::traffic_taken::Refusal;

fn flat(points: &PackedVector2Array) -> Vec<[f32; 2]> {
    points.as_slice().iter().map(|p| [p.x, p.y]).collect()
}

#[godot_api(secondary)]
impl TrafficSimNative {
    /// Answers of `take` for a car somebody else has, and one out of reach.
    #[constant]
    const TAKEN_GONE: i64 = -1;
    #[constant]
    const TAKEN_TOO_FAR: i64 = -2;

    /// A player at `by` (xz) wants the car with number `id`: its index, which the caller has to
    /// `remove` now, or one of the refusals.
    #[func]
    fn take(&mut self, id: i64, by: Vector2) -> i64 {
        let Some(sim) = self.sim.as_mut() else {
            return Self::TAKEN_GONE;
        };
        match sim.take(id, [by.x, by.y]) {
            Ok(i) => i as i64,
            Err(Refusal::Gone) => Self::TAKEN_GONE,
            Err(Refusal::TooFar) => Self::TAKEN_TOO_FAR,
        }
    }

    /// `delta` seconds later players still have the cars `held`: numbers due to come back.
    #[func]
    fn rest_taken(&mut self, delta: f64, held: PackedInt64Array) -> PackedInt64Array {
        let Some(sim) = self.sim.as_mut() else {
            return PackedInt64Array::new();
        };
        PackedInt64Array::from(sim.rest_taken(delta as f32, held.as_slice()))
    }

    /// Puts car `id` back as the last one, away from `players` (xz); the caller has to `attach`
    /// its node. false = no room right now, or it is there already.
    #[func]
    fn bring_back(&mut self, id: i64, players: PackedVector2Array) -> bool {
        (self.sim.as_mut()).is_some_and(|s| s.bring_back(id, &flat(&players)))
    }

    /// Cars missing from the traffic for `TrafficCodec` (count u16, a number u16 each).
    #[func]
    fn pack_taken(&self) -> PackedByteArray {
        let taken = self.sim.as_ref().map_or(&[][..], |s| &s.taken);
        let mut out = (taken.len() as u16).to_le_bytes().to_vec();
        for t in taken {
            out.extend_from_slice(&(t.id as u16).to_le_bytes());
        }
        PackedByteArray::from(out)
    }
}
