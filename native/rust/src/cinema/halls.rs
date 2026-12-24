//! All halls somebody sits in, for the server (`CinemaHalls` in GDScript). Not saved: a hall
//! ends when the last viewer leaves.

use std::collections::BTreeMap;

use godot::prelude::*;
use serde_json::{Value, json};

use super::hall::{ERR_INVALID, Hall, Viewer};

/// A hall belongs to a building; whoever is farther away from it (m) cannot be inside.
const MAX_DISTANCE: f64 = 90.0;
const ERR_OUTSIDE: &str = "Geh zuerst in einen Kinosaal";
const ERR_AWAY: &str = "Du bist nicht in diesem Kino";

#[derive(Default)]
struct Halls(BTreeMap<String, Hall>);

impl Halls {
    fn hall_of(&self, id: &str) -> Option<&String> {
        let found = self.0.iter().find(|(_, hall)| hall.has(id));
        found.map(|(key, _)| key)
    }

    fn change(
        &mut self,
        viewer: Viewer,
        at: (f64, f64),
        change: &Value,
        now: i64,
    ) -> Result<(), &'static str> {
        if change["aktion"] == "betreten" {
            let key = key_of(change).ok_or(ERR_INVALID)?;
            if !near(&key, at) {
                return Err(ERR_AWAY);
            }
            return self.enter(key, viewer);
        }
        let key = self.hall_of(&viewer.id).cloned().ok_or(ERR_OUTSIDE)?;
        match self.0.get_mut(&key) {
            Some(hall) => hall.change(&viewer.id, change, now),
            None => Err(ERR_OUTSIDE),
        }
    }

    fn enter(&mut self, key: String, viewer: Viewer) -> Result<(), &'static str> {
        if self.hall_of(&viewer.id).is_some_and(|old| *old != key) {
            self.leave(&viewer.id);
        }
        match self.0.get_mut(&key) {
            Some(hall) => hall.enter(viewer),
            None => {
                self.0.insert(key, Hall::new(viewer));
                Ok(())
            }
        }
    }

    fn leave(&mut self, id: &str) {
        self.0.retain(|_, hall| !(hall.has(id) && hall.leave(id)));
    }

    fn view(&self, id: &str, now: i64) -> Value {
        let Some((key, hall)) = self.hall_of(id).and_then(|k| self.0.get_key_value(k)) else {
            return json!({});
        };
        let (building, name) = key.split_once('#').unwrap_or((key, ""));
        let mut view = hall.view(id, now);
        view["gebaeude"] = building.into();
        view["saal"] = name.into();
        view
    }
}

/// `<group/model@x,z>#<hall>`.
fn key_of(change: &Value) -> Option<String> {
    let (building, hall) = (change["gebaeude"].as_str()?, change["saal"].as_str()?);
    let plain = |c: char| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '_';
    let valid = !hall.is_empty() && hall.len() <= 24 && hall.chars().all(plain);
    let key = format!("{building}#{hall}");
    (valid && building.len() <= 96 && !building.contains('#') && place_of(&key).is_some())
        .then_some(key)
}

fn place_of(key: &str) -> Option<(f64, f64)> {
    let place = key.split('#').next()?.rsplit_once('@')?.1;
    let (x, z) = place.split_once(',')?;
    Some((x.parse::<i32>().ok()?.into(), z.parse::<i32>().ok()?.into()))
}

fn near(key: &str, at: (f64, f64)) -> bool {
    place_of(key).is_some_and(|(x, z)| (x - at.0).hypot(z - at.1) <= MAX_DISTANCE)
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct CinemaHalls {
    halls: Halls,
}

#[godot_api]
impl CinemaHalls {
    /// Applies the JSON object `change` (`{aktion, …}`) of a player standing at `x`, `z`.
    /// Returns the reason if it is refused, otherwise "".
    #[func]
    fn change(
        &mut self,
        player: GString,
        name: GString,
        at: Vector2,
        change: GString,
        now_ms: i64,
    ) -> GString {
        let viewer = Viewer {
            id: player.to_string(),
            name: name.to_string(),
        };
        let change = serde_json::from_str(&change.to_string()).unwrap_or(Value::Null);
        let at = (f64::from(at.x), f64::from(at.y));
        let result = self.halls.change(viewer, at, &change, now_ms);
        GString::from(result.err().unwrap_or_default())
    }

    #[func]
    fn leave(&mut self, player: GString) {
        self.halls.leave(&player.to_string());
    }

    /// False if the player sits in a hall but stands elsewhere, for example after a jump.
    #[func]
    fn is_plausible(&self, player: GString, at: Vector2) -> bool {
        let key = self.halls.hall_of(&player.to_string());
        key.is_none_or(|key| near(key, (f64::from(at.x), f64::from(at.y))))
    }

    /// Everybody in the hall of `player`, including the player; empty outside.
    #[func]
    fn viewers_with(&self, player: GString) -> PackedStringArray {
        let hall = self.halls.hall_of(&player.to_string());
        let hall = hall.and_then(|key| self.halls.0.get(key));
        let viewers = hall.map(|h| h.viewers.as_slice()).unwrap_or_default();
        viewers.iter().map(|v| GString::from(&v.id)).collect()
    }

    /// Starts the next films; returns the viewers of the halls that changed.
    #[func]
    fn settle(&mut self, now_ms: i64) -> PackedStringArray {
        let mut out = PackedStringArray::new();
        for hall in self.halls.0.values_mut() {
            if hall.settle(now_ms) {
                out.extend(hall.viewers.iter().map(|v| GString::from(&v.id)));
            }
        }
        out
    }

    /// The hall of `player` as JSON (see `Hall::view`), `{}` outside.
    #[func]
    fn view(&self, player: GString, now_ms: i64) -> GString {
        GString::from(&self.halls.view(&player.to_string(), now_ms).to_string())
    }
}

#[cfg(test)]
#[path = "halls_tests.rs"]
mod tests;
