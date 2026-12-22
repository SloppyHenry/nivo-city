//! Relationships of a player with residents (section `beziehungen`), modelled on `ruf.rs`:
//! one value per resident from -100 (enemy) to 100 (friend). Knocking someone down or
//! nearly hitting them lowers it, helping and finished errands raise it. Getting to know a
//! resident puts them into the contacts (`kontakte.rs`); reaching a friendly stage for the
//! first time brings a message from them (`post.rs`).
//!
//! Stored as `{"bew:<id>": {"wert": n, "kennt": bool, "seit": t, "stufe": s}}`.

use serde_json::{Map, Value, json};

pub const MIN: i64 = -100;
pub const MAX: i64 = 100;
/// At most this many residents per player; the most neutral unknown ones fall out.
pub const MAX_EINTRAEGE: usize = 300;
/// One report changes a value at most this much (accidents, help).
pub const MAX_SCHRITT: i64 = 40;

/// Whether `id` names a resident (`bew:<number>`).
pub fn ist_bewohner(id: &str) -> bool {
    crate::sim::bewohner::id_of(id).is_some()
}

/// Stage of a value: 0 enemy, 1 cool, 2 neutral, 3 friendly, 4 friend.
pub fn stufe(wert: i64) -> i64 {
    match wert {
        ..=-60 => 0,
        -59..=-20 => 1,
        -19..=19 => 2,
        20..=59 => 3,
        _ => 4,
    }
}

/// Word for a stage, shown in the contacts.
pub fn wort(stufe: i64) -> &'static str {
    [
        "verfeindet",
        "abweisend",
        "neutral",
        "freundlich",
        "befreundet",
    ][stufe.clamp(0, 4) as usize]
}

fn eintrag(v: &Value) -> Option<Value> {
    let wert = v["wert"].as_f64()?.round() as i64;
    Some(json!({
        "wert": wert.clamp(MIN, MAX),
        "kennt": v["kennt"].as_bool().unwrap_or(false),
        "seit": v["seit"].as_f64().unwrap_or(0.0).max(0.0) as i64,
        "stufe": v["stufe"].as_f64().map_or(2, |s| (s as i64).clamp(0, 4)),
    }))
}

/// A stored section: unknown keys and broken entries dropped, values clamped.
pub fn lesen(v: &Value) -> Value {
    let mut out = Map::new();
    for (k, e) in v.as_object().into_iter().flatten() {
        if let (true, Some(e)) = (ist_bewohner(k), eintrag(e)) {
            out.insert(k.clone(), e);
        }
    }
    if out.len() > MAX_EINTRAEGE {
        let mut keys: Vec<(String, i64)> = out
            .iter()
            .filter(|(_, e)| e["kennt"] != true)
            .map(|(k, e)| (k.clone(), e["wert"].as_i64().unwrap_or(0).abs()))
            .collect();
        keys.sort_by_key(|(_, a)| *a);
        for (k, _) in keys.into_iter().take(out.len() - MAX_EINTRAEGE) {
            out.remove(&k);
        }
    }
    Value::Object(out)
}

/// Value of `key` (0 if not known).
pub fn wert(section: &Value, key: &str) -> i64 {
    section[key]["wert"].as_i64().unwrap_or(0)
}

/// Changes `key` by `um` (limited to [`MAX_SCHRITT`]); returns the message text if this
/// reached a friendlier stage than ever before and the player knows the resident.
pub fn aendern(section: &mut Value, key: &str, um: i64, jetzt: i64) -> Option<String> {
    if !ist_bewohner(key) || !section.is_object() {
        return None;
    }
    let e = section
        .as_object_mut()?
        .entry(key.to_string())
        .or_insert_with(|| json!({"wert": 0, "kennt": false, "seit": jetzt, "stufe": 2}));
    let neu =
        (e["wert"].as_i64().unwrap_or(0) + um.clamp(-MAX_SCHRITT, MAX_SCHRITT)).clamp(MIN, MAX);
    e["wert"] = neu.into();
    let (s, vorher) = (stufe(neu), e["stufe"].as_i64().unwrap_or(2));
    if s > vorher && s >= 3 {
        e["stufe"] = s.into();
        if e["kennt"] == true {
            return Some(dank(key, s));
        }
    }
    None
}

/// Message of a resident who became friendlier.
fn dank(key: &str, stufe: i64) -> String {
    let id = crate::sim::bewohner::id_of(key).unwrap_or(0);
    let name = crate::sim::bewohner::name(id);
    let vor = name.split(' ').next().unwrap_or("");
    if stufe >= 4 {
        format!(
            "Hey, hier ist {vor}! Schön, dass man sich auf dich verlassen kann. Melde dich mal!"
        )
    } else {
        format!("Hallo, {vor} hier. Danke noch mal, das war echt nett von dir.")
    }
}

/// The player got to know `key`: marked as known (value at least 5).
pub fn kennenlernen(section: &mut Value, key: &str, jetzt: i64) -> bool {
    if !ist_bewohner(key) || !section.is_object() {
        return false;
    }
    aendern(section, key, 0, jetzt);
    let e = &mut section[key];
    let neu = e["kennt"] != true;
    e["kennt"] = true.into();
    if neu {
        e["wert"] = e["wert"].as_i64().unwrap_or(0).max(5).into();
    }
    neu
}

/// Label of a resident contact from [`namen`]: (name, role text).
pub fn beschriftung(key: &str, shown: &Value) -> Option<(String, String)> {
    let id = crate::sim::bewohner::id_of(key)?;
    let wert = shown["beziehung"].as_i64().unwrap_or(0);
    let name = crate::sim::bewohner::name(id);
    Some((name, format!("Bewohner · {}", wort(stufe(wert)))))
}

#[cfg(test)]
#[path = "beziehung_tests.rs"]
mod tests;
