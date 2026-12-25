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
    /// The same for cars that have been waiting for very long ([`super::patience`]).
    pub turns: Vec<(i32, i64)>,
    /// Cars too near to stop gently for a turn: they still go first.
    pub near: Vec<i64>,
}

impl Gate {
    pub fn is_gated(&self, link: i32) -> bool {
        self.conflicts.contains_key(&link)
    }

    /// Reserves `link` for car `id`; otherwise the car (id) it has to wait for. The cars in
    /// `past` do not count ([`super::knots`]).
    pub fn try_enter(&mut self, link: i32, id: i64, now_ms: i64, past: &[i64]) -> Result<(), i64> {
        if let Some(list) = self.conflicts.get(&link) {
            let other = |u: &&(i32, i64)| u.1 != id && list.contains(&u.0);
            if let Some(u) = self.urgent.iter().find(other)
                && !self.urgent.iter().any(|u| u.1 == id)
            {
                return Err(u.1);
            }
            if let Some(o) = self.turn_of_other(link, id) {
                return Err(o);
            }
            let held = list.iter().filter_map(|c| self.holders.get(c)).flatten();
            let first = held
                .filter(|&(o, t)| *o != id && now_ms - t < HOLD_MAX_MS && !past.contains(o))
                .map(|(o, _)| *o)
                .min();
            if let Some(o) = first {
                return Err(o);
            }
        }
        self.holders.entry(link).or_default().insert(id, now_ms);
        Ok(())
    }

    /// The car across `link` that has waited so long that `id` has to let it go first.
    pub fn turn_of_other(&self, link: i32, id: i64) -> Option<i64> {
        if self.turns.is_empty() || self.near.contains(&id) {
            return None;
        }
        let list = self.conflicts.get(&link)?;
        let siren = self.urgent.iter().any(|u| u.1 == id);
        let turn = (self.turns.iter()).find(|t| t.1 != id && list.contains(&t.0));
        turn.map(|t| t.1).filter(|_| !siren)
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
        assert_eq!(g.try_enter(1, 10, 0, &[]), Ok(()));
        assert_eq!(g.try_enter(2, 99, 10, &[]), Err(10), "still taken");
        g.urgent.push((2, 99));
        assert_eq!(g.try_enter(1, 11, 20, &[]), Err(99), "no more cars across");
        g.leave(1, 10);
        assert_eq!(g.try_enter(2, 99, 30, &[]), Ok(()));
    }
}
