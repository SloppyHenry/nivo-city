//! Reads a stored `leben` section. Godot writes every number as a float, and saves may be
//! damaged: broken entries are dropped one by one, broken values give defaults.

use serde_json::Value;

use super::besitz::{self, Fahrzeug, Immobilie, MODELL_PLATZHALTER};
use super::jobs::Schicht;
use super::kontakte::{self, Art};
use super::ruf::Ruf;
use super::{Leben, jobs};

const MAX_TEXT: usize = 64;
const MAX_POS: f64 = 1.0e6;

fn zahl(v: &Value, key: &str) -> Option<f64> {
    v.get(key)?.as_f64().filter(|f| f.is_finite())
}

fn ganz(v: &Value, key: &str) -> Option<i64> {
    zahl(v, key).map(|f| f as i64)
}

fn text(v: &Value, key: &str) -> Option<String> {
    let s = v.get(key)?.as_str()?;
    (!s.is_empty() && s.chars().count() <= MAX_TEXT).then(|| s.to_string())
}

fn ort(v: &Value) -> Option<(f64, f64)> {
    let (x, z) = (zahl(v, "x")?, zahl(v, "z")?);
    (x.abs() < MAX_POS && z.abs() < MAX_POS).then_some((x, z))
}

fn liste<'a>(v: &'a Value, key: &str) -> &'a [Value] {
    v.get(key)
        .and_then(Value::as_array)
        .map_or(&[], Vec::as_slice)
}

fn immobilie(v: &Value) -> Option<Immobilie> {
    let (x, z) = ort(v)?;
    Some(Immobilie {
        id: text(v, "id")?,
        typ: text(v, "typ")?,
        x,
        z,
        seit: ganz(v, "seit").unwrap_or(0),
    })
}

fn fahrzeug(v: &Value) -> Option<Fahrzeug> {
    let (x, z) = ort(v)?;
    Some(Fahrzeug {
        id: text(v, "id")?,
        typ: text(v, "typ")?,
        modell: text(v, "modell").unwrap_or_else(|| MODELL_PLATZHALTER.to_string()),
        x,
        z,
        seit: ganz(v, "seit").unwrap_or(0),
        akku: ganz(v, "akku").unwrap_or(100).clamp(0, 100),
        akku_max: ganz(v, "akku_max").unwrap_or(0).max(0),
    })
}

fn schicht(v: &Value) -> Option<Schicht> {
    let def = jobs::job(&text(v, "job")?)?;
    let (start, ende) = (ganz(v, "start")?, ganz(v, "ende")?);
    (ende > start && start >= 0).then(|| Schicht {
        job: def.id.clone(),
        name: def.name.clone(),
        start,
        ende,
    })
}

/// The section from `v`; a missing or broken one gives the life of a new player.
pub fn lesen(v: &Value, jetzt: i64) -> Leben {
    let mut out = Leben::neu(jetzt);
    if !v.is_object() {
        return out;
    }
    if let Some(r) = v.get("ruf") {
        out.ruf = Ruf::neu(
            ganz(r, "ansehen").unwrap_or(out.ruf.ansehen),
            ganz(r, "strassenruf").unwrap_or(out.ruf.strassenruf),
        );
    }
    for item in liste(v, "immobilien").iter().filter_map(immobilie) {
        let _ = besitz::erhalten(&mut out, item);
    }
    for item in liste(v, "fahrzeuge").iter().filter_map(fahrzeug) {
        let _ = besitz::erhalten(&mut out, item);
    }
    out.schicht = v.get("schicht").and_then(schicht);
    // A stored list replaces the starting contacts, even when empty.
    if v.get("kontakte").is_some_and(Value::is_array) {
        out.kontakte.clear();
        for item in liste(v, "kontakte") {
            let art = match item.get("art").and_then(Value::as_str) {
                Some("npc") => Art::Npc,
                Some("spieler") => Art::Spieler,
                _ => continue,
            };
            let Some(id) = text(item, "id") else { continue };
            let seit = ganz(item, "seit").unwrap_or(0);
            let _ = kontakte::hinzufuegen(&mut out, &id, art, seit);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn a_missing_section_gives_a_new_life() {
        assert_eq!(lesen(&Value::Null, 7), Leben::neu(7));
        assert_eq!(lesen(&json!({}), 7), Leben::neu(7));
    }

    #[test]
    fn round_trip_with_floats_as_godot_writes_them() {
        let raw = json!({
            "ruf": {"ansehen": 55.0, "strassenruf": 3.0},
            "immobilien": [{"id": "wg", "typ": "wg_zimmer", "x": 1.5, "z": 2.0, "seit": 9.0}],
            "fahrzeuge": [{"id": "rad", "typ": "fahrrad", "x": 0.0, "z": 0.0}],
            "schicht": {"job": "pommesbude", "start": 1800000000.0, "ende": 1800000480.0},
            "kontakte": [],
        });
        let first = lesen(&raw, 0);
        assert_eq!(first.ruf, Ruf::neu(55, 3));
        assert_eq!(first.fahrzeuge[0].modell, MODELL_PLATZHALTER);
        assert_eq!(first.schicht.as_ref().unwrap().ende, 1_800_000_480);
        assert!(first.kontakte.is_empty());
        let again = lesen(&serde_json::to_value(&first).unwrap(), 99);
        assert_eq!(first, again);
    }

    #[test]
    fn broken_entries_are_dropped_one_by_one() {
        let raw = json!({
            "ruf": {"ansehen": 1.0e30, "strassenruf": "viel"},
            "immobilien": [7, {"id": "ok", "typ": "loft", "x": 0, "z": 0}, {"id": ""}],
            "fahrzeuge": "keine",
            "schicht": {"job": "astronaut", "start": 1, "ende": 2},
            "kontakte": [{"id": "npc:weg", "art": "npc"}, {"id": "ben", "art": "spieler"}],
        });
        let out = lesen(&raw, 0);
        assert_eq!(out.ruf, Ruf::neu(100, 0));
        assert_eq!(out.immobilien.len(), 1);
        assert!(out.fahrzeuge.is_empty() && out.schicht.is_none());
        assert_eq!(out.kontakte.len(), 1);
    }
}
