//! `FleetNative`: the server's boats for GDScript (`BoatDesk` in `src/game/server/`).

use super::fleet::{Fleet, NO_WATER};
use crate::water::query::native::WaterQueryNative;
use godot::prelude::*;

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct FleetNative {
    fleet: Fleet,
}

fn text(r: Result<(), &'static str>) -> GString {
    GString::from(r.err().unwrap_or(""))
}

#[godot_api]
impl FleetNative {
    /// New boats at the berths (x, z, yaw).
    #[func]
    fn moor(&mut self, berths: PackedVector3Array) {
        let list: Vec<[f32; 3]> = berths.as_slice().iter().map(|b| [b.x, b.y, b.z]).collect();
        self.fleet.moor(&list);
    }

    #[func]
    fn count(&self) -> i64 {
        self.fleet.boats.len() as i64
    }

    /// Where boat `nr` lies or drives (x, z, yaw).
    #[func]
    fn pose(&self, nr: i64) -> Vector3 {
        let b = usize::try_from(nr)
            .ok()
            .and_then(|i| self.fleet.boats.get(i));
        b.map_or(Vector3::ZERO, |b| Vector3::new(b.at[0], b.at[1], b.yaw))
    }

    /// Player id of the driver of boat `nr`; empty = free.
    #[func]
    fn driver(&self, nr: i64) -> GString {
        let b = usize::try_from(nr)
            .ok()
            .and_then(|i| self.fleet.boats.get(i));
        b.map_or(GString::new(), |b| GString::from(b.driver.as_str()))
    }

    /// Number of the boat `player` drives, -1 = none.
    #[func]
    fn driven_by(&self, player: GString) -> i64 {
        let nr = self.fleet.driven_by(&player.to_string());
        nr.map_or(-1, |i| i as i64)
    }

    /// `player` at `from` takes boat `nr`; the reason if they may not.
    #[func]
    fn board(&mut self, player: GString, nr: i64, from: Vector2) -> GString {
        let nr = usize::try_from(nr).unwrap_or(usize::MAX);
        text(self.fleet.board(&player.to_string(), nr, [from.x, from.y]))
    }

    /// May the driver report the boat at `at` facing `yaw`? The reason if not.
    #[func]
    fn check(
        &self,
        water: Option<Gd<WaterQueryNative>>,
        player: GString,
        at: Vector2,
        yaw: f32,
    ) -> GString {
        let Some(water) = water else {
            return GString::from(NO_WATER);
        };
        let w = water.bind();
        text(
            self.fleet
                .check(w.scene(), &player.to_string(), [at.x, at.y], yaw),
        )
    }

    /// The boat of `player` is at `at` now.
    #[func]
    fn put(&mut self, player: GString, at: Vector2, yaw: f32) {
        self.fleet.put(&player.to_string(), [at.x, at.y], yaw);
    }

    /// `player` left their boat at time `now` (s); false if they had none.
    #[func]
    fn leave(&mut self, player: GString, now: f64) -> bool {
        self.fleet.leave(&player.to_string(), now)
    }

    /// Unused boats go home; true if one moved. `people`: where the players are.
    #[func]
    fn tick(&mut self, now: f64, people: PackedVector2Array) -> bool {
        let people: Vec<[f32; 2]> = people.as_slice().iter().map(|p| [p.x, p.y]).collect();
        self.fleet.tick(now, &people)
    }
}
