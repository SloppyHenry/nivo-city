//! Right of way at junctions without a traffic light like `JunctionGate` (src/world/traffic/lanes/
//! junction_gate.gd). `JunctionGate.build` still computes the conflicts.

use std::collections::HashMap;

/// A reservation expires after this time (ms).
pub const HOLD_MAX_MS: i64 = 15000;

#[derive(Default, Clone, Debug)]
pub struct Gate {
    /// Abbiegeweg -> kreuzende Abbiegewege.
    pub conflicts: HashMap<i32, Vec<i32>>,
    /// Turn path -> (car ID -> reservation time in ms).
    holders: HashMap<i32, HashMap<i64, i64>>,
    /// Turn paths a car with siren waits for: nobody else enters across them.
    pub urgent: Vec<(i32, i64)>,
}

impl Gate {
    pub fn is_gated(&self, link: i32) -> bool {
        self.conflicts.contains_key(&link)
    }

    pub fn try_enter(&mut self, link: i32, id: i64, now_ms: i64) -> bool {
        if let Some(list) = self.conflicts.get(&link) {
            let other = |&(l, o): &(i32, i64)| o != id && list.contains(&l);
            if self.urgent.iter().any(other) && !self.urgent.iter().any(|u| u.1 == id) {
                return false;
            }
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_waiting_siren_goes_before_the_next_ones() {
        let mut g = Gate::default();
        g.conflicts.insert(1, vec![2]);
        g.conflicts.insert(2, vec![1]);
        assert!(g.try_enter(1, 10, 0));
        assert!(!g.try_enter(2, 99, 10), "still taken");
        g.urgent.push((2, 99));
        assert!(!g.try_enter(1, 11, 20), "no more cars across");
        g.leave(1, 10);
        assert!(g.try_enter(2, 99, 30));
    }
}
