//! Primary apartment: every player gets a home in a residential building of the map
//! the first time they join. New players start at its front door, so nobody appears
//! at random on the street, and players are spread over the houses instead of all
//! sharing the same one.

use serde_json::Value;

use super::Leben;
use super::besitz::{self, Immobilie};

/// Property type of the primary apartment.
pub const TYP: &str = "wohnung";
/// Prefix of the apartment id; the rest is the house id.
pub const PREFIX: &str = "wohnung@";

/// A residential building that can take players.
#[derive(Clone, Debug, PartialEq)]
pub struct Haus {
    pub id: String,
    pub x: f64,
    pub z: f64,
    /// Apartments in the building (at least 1).
    pub plaetze: u32,
    /// Room model of its apartments ("" = unknown).
    pub raum: String,
}

/// Houses from JSON `[{"id", "x", "z", "plaetze"}]`; broken entries are skipped.
pub fn haeuser(v: &Value) -> Vec<Haus> {
    let Some(list) = v.as_array() else {
        return Vec::new();
    };
    list.iter()
        .filter_map(|h| {
            let id = h.get("id")?.as_str()?.trim();
            let (x, z) = (h.get("x")?.as_f64()?, h.get("z")?.as_f64()?);
            if id.is_empty() || id.len() > 96 || !x.is_finite() || !z.is_finite() {
                return None;
            }
            let plaetze = h.get("plaetze").and_then(Value::as_u64).unwrap_or(1);
            Some(Haus {
                id: id.to_string(),
                x,
                z,
                plaetze: plaetze.clamp(1, 999) as u32,
                raum: h
                    .get("raum")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_string(),
            })
        })
        .collect()
}

/// The player's primary apartment, if any.
pub fn wohnung(leben: &Leben) -> Option<&Immobilie> {
    leben.immobilien.iter().find(|i| i.typ == TYP)
}

/// House id of an apartment entry.
pub fn haus_von(i: &Immobilie) -> &str {
    i.id.strip_prefix(PREFIX).unwrap_or(&i.id)
}

/// The primary apartment is in `haus` from now on (`umzug.rs`); everything else stays.
pub fn umschreiben(leben: &mut Leben, haus: &Haus) {
    if let Some(i) = leben.immobilien.iter_mut().find(|i| i.typ == TYP) {
        i.id = format!("{PREFIX}{}", haus.id);
        i.x = haus.x;
        i.z = haus.z;
    }
}

/// Gives the player an apartment if they have none yet. `belegt`: house ids of the
/// apartments all other players already have (one entry per player). Picks the house
/// with the lowest occupancy relative to its size; on a tie the one nearest to
/// `nahe` (the game passes the center of a random house), then by id, so the choice is deterministic.
/// Full houses are only used when every house is full. Returns true on a new apartment.
pub fn zuteilen(
    leben: &mut Leben,
    haeuser: &[Haus],
    belegt: &[String],
    nahe: (f64, f64),
    jetzt: i64,
) -> bool {
    if wohnung(leben).is_some() || haeuser.is_empty() {
        return false;
    }
    let zahl = |h: &Haus| belegt.iter().filter(|b| **b == h.id).count() as f64;
    let dist = |h: &Haus| (h.x - nahe.0).powi(2) + (h.z - nahe.1).powi(2);
    let best = haeuser
        .iter()
        .min_by(|a, b| {
            let (fa, fb) = (zahl(a) >= a.plaetze as f64, zahl(b) >= b.plaetze as f64);
            fa.cmp(&fb)
                .then((zahl(a) / a.plaetze as f64).total_cmp(&(zahl(b) / b.plaetze as f64)))
                .then(dist(a).total_cmp(&dist(b)))
                .then(a.id.cmp(&b.id))
        })
        .expect("not empty");
    let neu = Immobilie {
        id: format!("{PREFIX}{}", best.id),
        typ: TYP.to_string(),
        x: best.x,
        z: best.z,
        seit: jetzt,
    };
    besitz::erhalten(leben, neu).is_ok()
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn haus(id: &str, x: f64, plaetze: u32) -> Haus {
        Haus {
            id: id.into(),
            x,
            z: 0.0,
            plaetze,
            raum: String::new(),
        }
    }

    #[test]
    fn spreads_players_over_houses() {
        let hs = vec![haus("a", 0.0, 2), haus("b", 50.0, 2)];
        let mut belegt = Vec::new();
        for _ in 0..4 {
            let mut l = Leben::neu(0);
            assert!(zuteilen(&mut l, &hs, &belegt, (0.0, 0.0), 5));
            belegt.push(haus_von(wohnung(&l).unwrap()).to_string());
        }
        belegt.sort();
        assert_eq!(belegt, vec!["a", "a", "b", "b"]);
    }

    #[test]
    fn keeps_existing_home() {
        let hs = vec![haus("a", 0.0, 2)];
        let mut l = Leben::neu(0);
        assert!(zuteilen(&mut l, &hs, &[], (0.0, 0.0), 1));
        assert!(!zuteilen(&mut l, &hs, &[], (0.0, 0.0), 2));
        assert_eq!(l.immobilien.len(), 1);
        assert_eq!(l.immobilien[0].seit, 1);
    }

    #[test]
    fn full_houses_only_as_last_resort() {
        let hs = vec![haus("voll", 0.0, 1), haus("frei", 900.0, 1)];
        let mut l = Leben::neu(0);
        zuteilen(&mut l, &hs, &["voll".into()], (0.0, 0.0), 0);
        assert_eq!(haus_von(wohnung(&l).unwrap()), "frei");
    }

    #[test]
    fn nearest_house_on_tie() {
        let hs = vec![haus("fern", 500.0, 3), haus("nah", 10.0, 3)];
        let mut l = Leben::neu(0);
        zuteilen(&mut l, &hs, &[], (0.0, 0.0), 0);
        assert_eq!(haus_von(wohnung(&l).unwrap()), "nah");
    }

    #[test]
    fn reads_houses_and_skips_broken() {
        let v = json!([{"id": "a", "x": 1, "z": 2, "plaetze": 4}, {"id": ""}, {"x": 1}]);
        assert_eq!(
            haeuser(&v),
            vec![Haus {
                id: "a".into(),
                x: 1.0,
                z: 2.0,
                plaetze: 4,
                raum: String::new(),
            }]
        );
    }

    #[test]
    fn no_houses_no_home() {
        let mut l = Leben::neu(0);
        assert!(!zuteilen(&mut l, &[], &[], (0.0, 0.0), 0));
        assert!(wohnung(&l).is_none());
    }
}
