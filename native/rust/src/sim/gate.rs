//! Vorfahrt an Knoten ohne Ampel wie `JunctionGate` (src/world/traffic/lanes/
//! junction_gate.gd). Die Konflikte rechnet weiter `JunctionGate.build`.

use std::collections::HashMap;

/// Eine Reservierung verfällt nach dieser Zeit (ms).
pub const HOLD_MAX_MS: i64 = 15000;

#[derive(Default, Clone, Debug)]
pub struct Gate {
    /// Abbiegeweg -> kreuzende Abbiegewege.
    pub conflicts: HashMap<i32, Vec<i32>>,
    /// Abbiegeweg -> (Auto-ID -> Zeit der Reservierung in ms).
    holders: HashMap<i32, HashMap<i64, i64>>,
}

impl Gate {
    pub fn is_gated(&self, link: i32) -> bool {
        self.conflicts.contains_key(&link)
    }

    pub fn try_enter(&mut self, link: i32, id: i64, now_ms: i64) -> bool {
        if let Some(list) = self.conflicts.get(&link) {
            for c in list {
                if let Some(h) = self.holders.get(c)
                    && h.iter().any(|(&o, &t)| o != id && now_ms - t < HOLD_MAX_MS)
                {
                    return false;
                }
            }
        }
        self.holders.entry(link).or_default().insert(id, now_ms);
        true
    }

    pub fn leave(&mut self, link: i32, id: i64) {
        if let Some(h) = self.holders.get_mut(&link) {
            h.remove(&id);
        }
    }
}
