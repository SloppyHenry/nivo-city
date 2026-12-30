//! Reads a stored `leben` section. Godot writes every number as a float, and saves may be
//! damaged: broken entries are dropped one by one, broken values give defaults.

use serde_json::Value;

use super::besitz::{self, Fahrzeug, Immobilie, MODELL_PLATZHALTER};
use super::eauto::{self, Ladung};
use super::geraet::{self, Geraet, Huelle};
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
    let akku = ganz(v, "akku").unwrap_or(100).clamp(0, 100);
    let akku_max = ganz(v, "akku_max").unwrap_or(0).max(0);
    let wh = ganz(v, "wh")
        .unwrap_or(akku * akku_max / 100)
        .clamp(0, akku_max);
    Some(Fahrzeug {
        id: text(v, "id")?,
        typ: text(v, "typ")?,
        modell: text(v, "modell").unwrap_or_else(|| MODELL_PLATZHALTER.to_string()),
        x,
        z,
        seit: ganz(v, "seit").unwrap_or(0),
        akku: if akku_max > 0 {
            wh * 100 / akku_max
        } else {
            akku
        },
        akku_max,
        wh,
        abgestellt: v
            .get("abgestellt")
            .and_then(Value::as_bool)
            .unwrap_or(false),
        yaw: v
            .get("yaw")
            .and_then(Value::as_f64)
            .filter(|y| y.is_finite())
            .unwrap_or(0.0),
        hoehe: v
            .get("hoehe")
            .and_then(Value::as_f64)
            .filter(|y| y.is_finite()),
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
        runden: ganz(v, "runden").unwrap_or(0).max(0),
    })
}

fn huelle(v: &Value) -> Option<Huelle> {
    let h = Huelle {
        id: text(v, "id")?,
        farbe: text(v, "farbe")?,
        muster: text(v, "muster")?,
    };
    h.gueltig().then_some(h)
}

fn handy(v: &Value) -> Option<Geraet> {
    let g = Geraet {
        id: text(v, "id")?,
        modell: text(v, "modell")?,
        farbe: text(v, "farbe")?,
        huelle: v.get("huelle").and_then(huelle),
    };
    g.gueltig().then_some(g)
}

/// Phones and cases; a save without a usable phone keeps the starting one.
fn geraete(v: &Value, out: &mut Leben) {
    let gelesen: Vec<Geraet> = liste(v, "handys").iter().filter_map(handy).collect();
    if !gelesen.is_empty() {
        out.handys.clear();
        for g in gelesen {
            let huelle = g.huelle.clone();
            let id = g.id.clone();
            if geraet::erhalten(out, g).is_ok()
                && let Some(h) = huelle
                && geraet::huelle_erhalten(out, h.clone()).is_ok()
            {
                let _ = geraet::huelle_setzen(out, &id, &h.id);
            }
        }
        out.aktives_handy = out.handys[0].id.clone();
    }
    for h in liste(v, "huellen").iter().filter_map(huelle) {
        let _ = geraet::huelle_erhalten(out, h);
    }
    if let Some(id) = text(v, "aktives_handy") {
        let _ = geraet::waehlen(out, &id);
    }
}

/// The section from `v`; a missing or broken one gives the life of a new player.
pub fn lesen(v: &Value, jetzt: i64) -> Leben {
    let mut out = Leben::neu(jetzt);
    if !v.is_object() {
        eauto::sichern(&mut out, jetzt);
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
    super::eigentum::lesen(v, &mut out);
    eauto::sichern(&mut out, jetzt);
    out.schicht = v.get("schicht").and_then(schicht);
    out.erholung = super::jobs::erholung_lesen(v.get("erholung"));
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
    geraete(v, &mut out);
    for id in liste(v, "apps_gekauft").iter().filter_map(Value::as_str) {
        if super::laden::app(id).is_some() && !out.apps_gekauft.iter().any(|a| a == id) {
            out.apps_gekauft.push(id.to_string());
        }
    }
    super::inventar::lesen(v, &mut out);
    out.npc_auftrag = super::npc_auftrag::lesen(v);
    out.minispiel = super::minispiel::lesen(v);
    out.ladung = v.get("ladung").and_then(ladung);
    super::geschaeft::lesen(v, &mut out);
    out
}

fn ladung(v: &Value) -> Option<Ladung> {
    let wh_start = ganz(v, "wh_start")?.max(0);
    let wh_ziel = ganz(v, "wh_ziel")?;
    (wh_ziel > wh_start).then(|| Ladung {
        saeule: text(v, "saeule").unwrap_or_default(),
        start: ganz(v, "start").unwrap_or(0),
        wh_start,
        wh_ziel,
        bezahlt: ganz(v, "bezahlt").unwrap_or(0).max(0),
    })
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn a_missing_section_gives_a_new_life() {
        let mut neu = Leben::neu(7);
        eauto::sichern(&mut neu, 7);
        assert_eq!(lesen(&Value::Null, 7), neu);
        assert_eq!(lesen(&json!({}), 7), neu);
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
        assert_eq!(first.fahrzeuge[1].modell, MODELL_PLATZHALTER);
        assert_eq!(first.fahrzeuge[0].typ, eauto::TYP);
        assert_eq!(first.schicht.as_ref().unwrap().ende, 1_800_000_480);
        assert!(first.kontakte.is_empty());
        let again = lesen(&serde_json::to_value(&first).unwrap(), 99);
        assert_eq!(first, again);
    }

    #[test]
    fn an_old_save_gets_the_key_phone() {
        let out = lesen(&json!({"ruf": {}, "kontakte": []}), 0);
        assert_eq!(out.handys.len(), 1);
        assert_eq!(out.handys[0].modell, "tasten");
        assert_eq!(out.aktives_handy, out.handys[0].id);
    }

    #[test]
    fn phones_and_cases_survive_a_round_trip() {
        let raw = json!({
            "handys": [
                {"id": "a", "modell": "falt", "farbe": "#112233",
                 "huelle": {"id": "h1", "farbe": "#ff0000", "muster": "karo"}},
                {"id": "b", "modell": "klapp", "farbe": "#112233"},
            ],
            "huellen": [{"id": "h2", "farbe": "#00ff00", "muster": "punkte"},
                {"id": "h1", "farbe": "#00ff00", "muster": "punkte"}],
            "aktives_handy": "weg",
        });
        let first = lesen(&raw, 0);
        assert_eq!((first.handys.len(), first.huellen.len()), (1, 1));
        assert_eq!(first.aktives_handy, "a");
        assert_eq!(first.handys[0].huelle.as_ref().unwrap().id, "h1");
        assert_eq!(lesen(&serde_json::to_value(&first).unwrap(), 0), first);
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
        assert!(out.fahrzeuge.len() == 1 && out.schicht.is_none());
        assert_eq!(out.kontakte.len(), 1);
    }
}
