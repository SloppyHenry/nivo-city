//! Mood of a home: colour and brightness per lamp, light scenes (built-in "Abend", "Party",
//! "Aus" and own saved ones) and neon signs with an own text. The server checks every text
//! (length, letters, a simple word block list), everyone in the room sees the same.

use std::collections::BTreeMap;

use serde::Serialize;
use serde_json::Value;

use super::einrichtung::WohnungStand;
use super::einrichtung_nutzung::{self as nutzung, LAMPE};
use super::moebel_katalog as kat;

/// Lamp colours (the game maps them to `NeonPalette`).
pub const FARBEN: &[&str] = &["warm", "kalt", "pink", "cyan", "violett", "gruen", "gelb"];
pub const HELL_MIN: i64 = 10;
pub const HELL_MAX: i64 = 100;
pub const SCHILD_MAX: usize = 16;
const MAX_SZENEN: usize = 6;
/// Built-in scenes.
pub const SZENEN: &[&str] = &["abend", "party", "aus"];
/// Simple block list for sign texts (whole words, lower case, umlauts folded).
const GESPERRT: &[&str] = &[
    "arsch",
    "fick",
    "ficken",
    "fotze",
    "hure",
    "nazi",
    "hitler",
    "wichser",
    "schlampe",
    "spast",
    "missgeburt",
    "kanake",
    "neger",
    "fuck",
    "shit",
    "bitch",
    "cunt",
    "nigger",
];

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Licht {
    pub farbe: String,
    pub hell: i64,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Schild {
    pub text: String,
    pub farbe: String,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Szene {
    pub an: Vec<String>,
    pub licht: BTreeMap<String, Licht>,
}

fn farbe(raw: &str) -> Result<String, &'static str> {
    FARBEN
        .iter()
        .find(|f| **f == raw)
        .map(|f| f.to_string())
        .ok_or("Unbekannte Lichtfarbe")
}

fn ist_lampe(stand: &WohnungStand, uid: &str) -> bool {
    stand
        .moebel
        .iter()
        .find(|m| m.uid == uid)
        .and_then(|m| kat::moebel_by_id(&m.teil))
        .is_some_and(|d| nutzung::nutzung(d) == LAMPE)
}

/// `licht` `{uid, farbe, hell}`: colour and brightness of one lamp.
pub fn licht_setzen(stand: &mut WohnungStand, a: &Value) -> Result<(), &'static str> {
    let uid = a.get("uid").and_then(Value::as_str).unwrap_or("");
    if !ist_lampe(stand, uid) {
        return Err("Das ist keine Lampe");
    }
    let hell = a
        .get("hell")
        .and_then(|v| v.as_f64())
        .unwrap_or(70.0)
        .round() as i64;
    let l = Licht {
        farbe: farbe(a.get("farbe").and_then(Value::as_str).unwrap_or("warm"))?,
        hell: hell.clamp(HELL_MIN, HELL_MAX),
    };
    stand.licht.insert(uid.to_string(), l);
    Ok(())
}

/// Sign text checked: 1–16 characters, letters, digits, spaces and `!?.-&♥`, no blocked word.
pub fn text_pruefen(raw: &str) -> Result<String, &'static str> {
    let t = raw.split_whitespace().collect::<Vec<_>>().join(" ");
    if t.is_empty() || t.chars().count() > SCHILD_MAX {
        return Err("Schildtext: 1 bis 16 Zeichen");
    }
    if !t
        .chars()
        .all(|c| c.is_alphanumeric() || " !?.-&♥".contains(c))
    {
        return Err("Nur Buchstaben, Ziffern und ! ? . - & ♥");
    }
    let flach: String = t
        .to_lowercase()
        .replace('ä', "ae")
        .replace('ö', "oe")
        .replace('ü', "ue")
        .replace('ß', "ss")
        .chars()
        .map(|c| if c.is_alphanumeric() { c } else { ' ' })
        .collect();
    let zusammen: String = flach.split_whitespace().collect();
    if flach.split_whitespace().any(|w| GESPERRT.contains(&w))
        || GESPERRT.iter().any(|g| g.len() > 4 && zusammen.contains(g))
    {
        return Err("Dieser Text ist nicht erlaubt");
    }
    Ok(t)
}

/// `schild` `{uid, text, farbe}` on a neon sign piece.
pub fn schild_setzen(stand: &mut WohnungStand, a: &Value) -> Result<(), &'static str> {
    let uid = a.get("uid").and_then(Value::as_str).unwrap_or("");
    let ok = stand
        .moebel
        .iter()
        .any(|m| m.uid == uid && m.teil.contains("neonschild"));
    if !ok {
        return Err("Das ist kein Neonschild");
    }
    let s = Schild {
        text: text_pruefen(a.get("text").and_then(Value::as_str).unwrap_or(""))?,
        farbe: farbe(a.get("farbe").and_then(Value::as_str).unwrap_or("pink"))?,
    };
    stand.schilder.insert(uid.to_string(), s);
    Ok(())
}

/// `szene_speichern` `{name}`: the lamps on now with their light.
pub fn szene_speichern(stand: &mut WohnungStand, a: &Value) -> Result<(), &'static str> {
    let name = a
        .get("name")
        .and_then(Value::as_str)
        .unwrap_or("")
        .trim()
        .to_lowercase();
    if name.is_empty() || name.chars().count() > 16 || SZENEN.contains(&name.as_str()) {
        return Err("Name 1 bis 16 Zeichen, nicht Abend/Party/Aus");
    }
    if !stand.szenen.contains_key(&name) && stand.szenen.len() >= MAX_SZENEN {
        return Err("Höchstens 6 eigene Szenen");
    }
    let an: Vec<String> = stand
        .an
        .iter()
        .filter(|u| ist_lampe(stand, u))
        .cloned()
        .collect();
    let licht = stand
        .licht
        .iter()
        .filter(|(u, _)| an.contains(u))
        .map(|(k, v)| (k.clone(), v.clone()))
        .collect();
    stand.szenen.insert(name, Szene { an, licht });
    Ok(())
}

/// Switches scene `name` (built-in or saved): lamps on/off and their light.
pub fn szene(stand: &mut WohnungStand, name: &str) -> Result<(), &'static str> {
    let lampen: Vec<String> = stand
        .moebel
        .iter()
        .filter(|m| ist_lampe(stand, &m.uid))
        .map(|m| m.uid.clone())
        .collect();
    stand.an.retain(|u| !lampen.contains(u));
    match name {
        "aus" => {}
        "abend" | "party" => {
            for (i, u) in lampen.iter().enumerate() {
                let (farbe, hell) = if name == "abend" {
                    ("warm", 45)
                } else {
                    (["pink", "cyan", "violett"][i % 3], 100)
                };
                stand.an.push(u.clone());
                stand.licht.insert(
                    u.clone(),
                    Licht {
                        farbe: farbe.to_string(),
                        hell,
                    },
                );
            }
        }
        _ => {
            let s = stand
                .szenen
                .get(name)
                .cloned()
                .ok_or("Diese Szene gibt es nicht")?;
            for u in s.an.iter().filter(|u| lampen.contains(u)) {
                stand.an.push(u.clone());
            }
            stand.licht.extend(s.licht);
        }
    }
    stand.szene = name.to_string();
    stand.rev += 1;
    Ok(())
}

/// Drops light and sign entries of pieces that are gone.
pub fn aufraeumen(stand: &mut WohnungStand) {
    let da: Vec<String> = stand.moebel.iter().map(|m| m.uid.clone()).collect();
    stand.licht.retain(|u, _| da.contains(u));
    stand.schilder.retain(|u, _| da.contains(u));
}

/// Stored lights, signs and scenes, sanitized.
pub fn lesen(
    v: &Value,
) -> (
    BTreeMap<String, Licht>,
    BTreeMap<String, Schild>,
    BTreeMap<String, Szene>,
) {
    let licht_aus = |x: &Value| {
        Some(Licht {
            farbe: farbe(x.get("farbe")?.as_str()?).ok()?,
            hell: x
                .get("hell")?
                .as_f64()?
                .round()
                .clamp(HELL_MIN as f64, HELL_MAX as f64) as i64,
        })
    };
    let karte = |k: &str| {
        v.get(k)
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default()
    };
    let licht = karte("licht")
        .iter()
        .filter_map(|(k, x)| Some((k.clone(), licht_aus(x)?)))
        .take(80)
        .collect();
    let schilder = karte("schilder")
        .iter()
        .filter_map(|(k, x)| {
            let text = text_pruefen(x.get("text")?.as_str()?).ok()?;
            Some((
                k.clone(),
                Schild {
                    text,
                    farbe: farbe(x.get("farbe")?.as_str()?).ok()?,
                },
            ))
        })
        .take(40)
        .collect();
    let szenen = karte("szenen")
        .iter()
        .filter_map(|(k, x)| {
            let an = nutzung::lesen_an(x.get("an"));
            let l = x
                .get("licht")
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            let licht = l
                .iter()
                .filter_map(|(u, y)| Some((u.clone(), licht_aus(y)?)))
                .collect();
            (k.chars().count() <= 16).then(|| (k.clone(), Szene { an, licht }))
        })
        .take(MAX_SZENEN)
        .collect();
    (licht, schilder, szenen)
}

#[cfg(test)]
#[path = "einrichtung_licht_tests.rs"]
mod tests;
