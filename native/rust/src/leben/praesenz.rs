//! Which players have the phone app open right now (never stored). Each app connection says so
//! and repeats it while it stays open; one that goes quiet or drops counts as closed.
//! Times are milliseconds from any steady clock.

use std::collections::{BTreeMap, BTreeSet};

/// An open app is heard from at least this often.
pub const STILLE_MS: i64 = 30_000;

#[derive(Default)]
pub struct Praesenz {
    /// (account, connection) → last sign of life of an open app.
    offen: BTreeMap<(String, i64), i64>,
}

impl Praesenz {
    pub fn ist_offen(&self, konto: &str) -> bool {
        self.offen.keys().any(|(k, _)| k == konto)
    }

    /// True if the account's state changed.
    pub fn melden(&mut self, konto: &str, verbindung: i64, offen: bool, jetzt: i64) -> bool {
        let vorher = self.ist_offen(konto);
        let key = (konto.to_string(), verbindung);
        if offen {
            self.offen.insert(key, jetzt);
        } else {
            self.offen.remove(&key);
        }
        vorher != offen && self.ist_offen(konto) != vorher
    }

    /// Drops quiet connections; returns the accounts that are closed now.
    pub fn verfallen(&mut self, jetzt: i64) -> Vec<String> {
        let mut weg = BTreeSet::new();
        self.offen.retain(|(konto, _), zuletzt| {
            let bleibt = jetzt - *zuletzt <= STILLE_MS;
            if !bleibt {
                weg.insert(konto.clone());
            }
            bleibt
        });
        weg.into_iter().filter(|k| !self.ist_offen(k)).collect()
    }

    /// Forgets every connection of the account; true if it was open.
    pub fn alle_zu(&mut self, konto: &str) -> bool {
        let vorher = self.ist_offen(konto);
        self.offen.retain(|(k, _), _| k != konto);
        vorher
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn two_devices_count_as_open_until_both_close() {
        let mut p = Praesenz::default();
        assert!(p.melden("anna", 1, true, 0));
        assert!(!p.melden("anna", 2, true, 0));
        assert!(!p.melden("anna", 1, false, 1));
        assert!(p.ist_offen("anna"));
        assert!(p.melden("anna", 2, false, 2));
        assert!(!p.melden("anna", 2, false, 3));
    }

    #[test]
    fn silence_closes_after_the_timeout() {
        let mut p = Praesenz::default();
        p.melden("anna", 1, true, 0);
        p.melden("ben", 2, true, 0);
        p.melden("ben", 2, true, 20_000);
        assert!(p.verfallen(STILLE_MS).is_empty());
        assert_eq!(p.verfallen(STILLE_MS + 1), vec!["anna".to_string()]);
        assert!(p.ist_offen("ben") && !p.ist_offen("anna"));
        assert!(p.alle_zu("ben"));
        assert!(!p.alle_zu("ben"));
    }
}
