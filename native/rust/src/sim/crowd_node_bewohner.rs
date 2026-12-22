//! Residents one gets to know ([`CrowdSimNative`], see [`super::bewohner`]).

use godot::prelude::*;

use super::bewohner;
use super::crowd_node::CrowdSimNative;

#[godot_api(secondary)]
impl CrowdSimNative {
    /// Nearest resident within `r` m of `at` (xz) to talk to; -1 if none.
    #[func]
    fn nearest_resident(&self, at: Vector2, r: f32) -> i64 {
        self.crowd
            .as_ref()
            .and_then(|c| bewohner::nearest(c, [at.x, at.y], r))
            .map_or(-1, |i| i as i64)
    }

    /// Card of person `i` as JSON: schluessel, name, tut, wohnt, arbeitet, eilig, gesellig.
    #[func]
    fn resident_card(&self, i: i64) -> GString {
        let Some(c) = self
            .crowd
            .as_ref()
            .filter(|c| (i as usize) < c.walkers.len())
        else {
            return GString::new();
        };
        GString::from(bewohner::card(c, i as usize).to_string().as_str())
    }

    /// Index of the resident `key` (`bew:<id>`); -1 if there is none.
    #[func]
    fn resident_index(&self, key: GString) -> i64 {
        let id = bewohner::id_of(&key.to_string());
        match (self.crowd.as_ref(), id) {
            (Some(c), Some(id)) => c
                .walkers
                .iter()
                .position(|w| w.id == id && w.resident.is_some())
                .map_or(-1, |i| i as i64),
            _ => -1,
        }
    }

    /// Players on the street: positions and per player their relationships
    /// ({"bew:<id>": value}); residents meet each of them accordingly.
    #[func]
    fn set_regards(&mut self, at: PackedVector2Array, maps: VarArray) {
        let Some(c) = self.crowd.as_mut() else {
            return;
        };
        c.regards.players = at
            .as_slice()
            .iter()
            .zip(maps.iter_shared())
            .map(|(p, m)| {
                let m: VarDictionary = m.try_to().unwrap_or_default();
                let regard = m
                    .iter_shared()
                    .filter_map(|(k, v)| {
                        let id = bewohner::id_of(&k.to_string())?;
                        Some((id, v.try_to::<i64>().ok()? as i32))
                    })
                    .collect();
                ([p.x, p.y], regard)
            })
            .collect();
    }

    /// Relationship changes since the last call, per player index of [`Self::set_regards`]:
    /// one dictionary {"bew:<id>": amount} for each of `players` players.
    #[func]
    fn take_regard_changes(&mut self, players: i64) -> VarArray {
        let mut out: Vec<VarDictionary> =
            (0..players.max(0)).map(|_| VarDictionary::new()).collect();
        if let Some(c) = self.crowd.as_mut() {
            for ((k, id), amount) in c.regards.changes.drain() {
                if let Some(d) = out.get_mut(k) {
                    d.set(bewohner::key(id), amount as i64);
                }
            }
        }
        out.iter().map(|d| d.to_variant()).collect()
    }

    /// Keeps resident `key` at the stored home and work spots (NAN for none).
    #[func]
    fn pin_resident(&mut self, key: GString, home: Vector2, work: Vector2) -> bool {
        let spot = |v: Vector2| (!v.x.is_nan()).then_some([v.x, v.y]);
        match (self.crowd.as_mut(), bewohner::id_of(&key.to_string())) {
            (Some(c), Some(id)) => bewohner::pin(c, id, spot(home), spot(work)),
            _ => false,
        }
    }
}
