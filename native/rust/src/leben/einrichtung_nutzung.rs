//! Using furniture in an apartment (not in the editor): sitting, sleeping, switching lamps,
//! TV, radio and stove, taking a snack from the fridge, the mirror. The server decides every use and
//! keeps it in the apartment state, so everyone in the room sees the same: what is switched
//! on (`an`, stored), who sits or lies where (`belegt`, only while the server runs).

use std::collections::BTreeMap;

use serde_json::{Value, json};

use super::einrichtung::WohnungStand;
use super::moebel_katalog::{self as kat, MoebelDef};

pub const SITZEN: &str = "sitzen";
pub const SCHLAFEN: &str = "schlafen";
pub const LAMPE: &str = "lampe";
pub const RADIO: &str = "radio";
pub const FERNSEHER: &str = "fernseher";
pub const KUEHLSCHRANK: &str = "kuehlschrank";
pub const SPIEGEL: &str = "spiegel";
pub const HERD: &str = "herd";
/// Taking a shower or a bath: the place is taken like a seat, the water runs meanwhile.
pub const DUSCHEN: &str = "duschen";
pub const BADEN: &str = "baden";
/// Station of a radio switched on without one chosen.
pub const START_SENDER: &str = "nachtschicht";
/// Snacks of the fridge (items of `gegenstaende.json`), one after another.
pub const SNACKS: &[&str] = &["apfel", "eistee", "schokoriegel", "limo", "brot", "wasser"];
/// Game seconds between two snacks of one player from one fridge.
pub const SNACK_PAUSE: i64 = 300;
/// Most switched-on pieces stored per apartment.
pub(super) const MAX_AN: usize = 80;

/// What using a piece did.
#[derive(Clone, Debug, PartialEq)]
pub enum Wirkung {
    Sitzen,
    Schlafen,
    Duschen,
    Baden,
    Aufstehen,
    Schalter { an: bool },
    Snack(String),
    Spiegel,
}

impl Wirkung {
    /// Short name for the client (`sitzen`, `schlafen`, `aufstehen`, `an`, `aus`, `snack`,
    /// `spiegel`).
    pub fn name(&self) -> &'static str {
        match self {
            Wirkung::Sitzen => SITZEN,
            Wirkung::Schlafen => SCHLAFEN,
            Wirkung::Duschen => DUSCHEN,
            Wirkung::Baden => BADEN,
            Wirkung::Aufstehen => "aufstehen",
            Wirkung::Schalter { an: true } => "an",
            Wirkung::Schalter { an: false } => "aus",
            Wirkung::Snack(_) => "snack",
            Wirkung::Spiegel => SPIEGEL,
        }
    }
}

/// Parts of the names of everything to sit on.
const SITZE: &[&str] = &[
    "sofa",
    "sessel",
    "stuhl",
    "hocker",
    "bank",
    "saalsitz",
    "kinositz",
    "luxussitz",
    "paerchensitz",
    "sitznische",
    "biergarnitur",
];

/// How a catalog piece is used, `""` for nothing.
pub fn nutzung(def: &MoebelDef) -> &'static str {
    let id = def.id.as_str();
    let hat = |teile: &[&str]| teile.iter().any(|t| id.contains(t));
    // Names that only sound like a seat, a radio or a fridge with food in it.
    if hat(&[
        "werkbank",
        "laborbank",
        "blutbank",
        "waschanlage",
        "hantelbank",
        "bankschalter",
    ]) {
        return "";
    }
    // Lamps over mirrors and beside beds are lamps.
    if def.untergruppe == "lampe" {
        LAMPE
    } else if def.untergruppe == "bett" || id.starts_with("bett") || id.contains("hochbett") {
        SCHLAFEN
    } else if hat(SITZE) && !hat(&["tisch", "schulbank"]) {
        SITZEN
    } else if hat(&["kuehlschrank"]) {
        KUEHLSCHRANK
    } else if hat(&["herd", "kochnische", "ofen"]) {
        HERD
    } else if id.starts_with("dusche") {
        DUSCHEN
    } else if hat(&["badewanne", "whirlpool"]) {
        BADEN
    } else if hat(&["spiegel"]) {
        SPIEGEL
    } else if hat(&["fernseher"]) {
        FERNSEHER
    } else if hat(&[
        "radio",
        "plattenspieler",
        "lautsprecher",
        "anlage",
        "musikbox",
    ]) {
        RADIO
    } else if hat(&["lampe", "leuchte"]) {
        LAMPE
    } else {
        ""
    }
}

/// Uses piece `uid` for `spieler` at game second `jetzt`. Using a seat or bed one occupies
/// stands up; a player sits or lies in one place only.
pub fn nutzen(
    stand: &mut WohnungStand,
    uid: &str,
    spieler: &str,
    jetzt: i64,
) -> Result<Wirkung, &'static str> {
    let teil = stand
        .moebel
        .iter()
        .find(|m| m.uid == uid)
        .map(|m| m.teil.clone())
        .ok_or("Das Möbel gibt es nicht mehr")?;
    let def = kat::moebel_by_id(&teil).ok_or("Das Möbel gibt es nicht mehr")?;
    let w = match nutzung(def) {
        SITZEN | SCHLAFEN => belegen(stand, uid, spieler, nutzung(def) == SCHLAFEN)?,
        LAMPE | RADIO | FERNSEHER | HERD => schalten(stand, uid)?,
        KUEHLSCHRANK => snack(stand, uid, spieler, jetzt)?,
        SPIEGEL => Wirkung::Spiegel,
        DUSCHEN | BADEN => super::einrichtung_teile::waschen(stand, uid, spieler, nutzung(def))?,
        _ => return Err("Damit kann man nichts machen"),
    };
    if w != Wirkung::Spiegel {
        stand.rev += 1;
    }
    Ok(w)
}

pub(super) fn belegen(
    stand: &mut WohnungStand,
    uid: &str,
    spieler: &str,
    bett: bool,
) -> Result<Wirkung, &'static str> {
    match stand.belegt.get(uid) {
        Some(p) if p == spieler => {
            super::einrichtung_teile::wasser_zu(stand, spieler);
            stand.belegt.remove(uid);
            return Ok(Wirkung::Aufstehen);
        }
        Some(_) => return Err("Da ist schon jemand"),
        None => {}
    }
    super::einrichtung_teile::wasser_zu(stand, spieler);
    stand.belegt.retain(|_, p| p != spieler);
    stand.belegt.insert(uid.to_string(), spieler.to_string());
    Ok(if bett {
        Wirkung::Schlafen
    } else {
        Wirkung::Sitzen
    })
}

fn schalten(stand: &mut WohnungStand, uid: &str) -> Result<Wirkung, &'static str> {
    if let Some(i) = stand.an.iter().position(|u| u == uid) {
        stand.an.remove(i);
        return Ok(Wirkung::Schalter { an: false });
    }
    if stand.an.len() >= MAX_AN {
        return Err("Zu viel eingeschaltet");
    }
    stand.an.push(uid.to_string());
    Ok(Wirkung::Schalter { an: true })
}

fn snack(
    stand: &mut WohnungStand,
    uid: &str,
    spieler: &str,
    jetzt: i64,
) -> Result<Wirkung, &'static str> {
    let key = format!("{spieler}|{uid}");
    if let Some(&ab) = stand.pausen.get(&key)
        && jetzt < ab
    {
        return Err("Der Kühlschrank ist gerade leer");
    }
    stand.pausen.insert(key, jetzt + SNACK_PAUSE);
    let n = (jetzt / SNACK_PAUSE).unsigned_abs() as usize + uid.len();
    Ok(Wirkung::Snack(SNACKS[n % SNACKS.len()].to_string()))
}

/// `spieler` leaves the apartment (or the server): their seat or bed is free again.
pub fn verlassen(stand: &mut WohnungStand, spieler: &str) -> bool {
    super::einrichtung_teile::wasser_zu(stand, spieler);
    let vorher = stand.belegt.len();
    stand.belegt.retain(|_, p| p != spieler);
    if stand.belegt.len() != vorher {
        stand.rev += 1;
        return true;
    }
    false
}

/// The station playing in the room: the chosen one while a radio is on, else None.
pub fn laeuft(stand: &WohnungStand) -> Option<&str> {
    let radio = stand.an.iter().any(|u| {
        stand
            .moebel
            .iter()
            .find(|m| &m.uid == u)
            .and_then(|m| kat::moebel_by_id(&m.teil))
            .is_some_and(|d| nutzung(d) == RADIO)
    });
    radio.then_some({
        if stand.sender.is_empty() {
            START_SENDER
        } else {
            stand.sender.as_str()
        }
    })
}

/// Chooses the station of the room's radios (`sender` must be a known station id).
pub fn sender_waehlen(stand: &mut WohnungStand, sender: &str) -> Result<(), &'static str> {
    stand.sender = sender_id(Some(sender)).ok_or("Unbekannter Sender")?;
    stand.rev += 1;
    Ok(())
}

/// A plausible station id (letters, digits, `_`), None otherwise.
pub fn sender_id(raw: Option<&str>) -> Option<String> {
    let s = raw?.trim();
    let ok = !s.is_empty() && s.len() <= 32;
    (ok && s.chars().all(|c| c.is_ascii_alphanumeric() || c == '_')).then(|| s.to_string())
}

/// Uids switched on that still exist (pieces sold or stored switch off).
pub fn aufraeumen(stand: &mut WohnungStand) {
    let da: Vec<String> = stand.moebel.iter().map(|m| m.uid.clone()).collect();
    stand.an.retain(|u| da.contains(u));
    stand.belegt.retain(|u, _| da.contains(u));
}

/// Stored list of switched-on uids, sanitized.
pub fn lesen_an(v: Option<&Value>) -> Vec<String> {
    v.and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(Value::as_str)
        .filter(|s| !s.is_empty() && s.len() <= 24)
        .take(MAX_AN)
        .map(str::to_string)
        .collect()
}

/// Who sleeps: the players lying in a bed of any of `staende`.
pub fn schlaefer<'a>(staende: impl Iterator<Item = &'a WohnungStand>) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    for st in staende {
        for (uid, p) in &st.belegt {
            let bett = st
                .moebel
                .iter()
                .find(|m| &m.uid == uid)
                .and_then(|m| kat::moebel_by_id(&m.teil))
                .is_some_and(|d| nutzung(d) == SCHLAFEN);
            if bett && !out.contains(p) {
                out.push(p.clone());
            }
        }
    }
    out
}

/// Usage of every catalog piece that has one: `{teil: nutzung}` for the clients.
pub fn tabelle() -> Value {
    let map: BTreeMap<&str, &str> = kat::katalog()
        .iter()
        .filter(|d| !nutzung(d).is_empty())
        .map(|d| (d.id.as_str(), nutzung(d)))
        .collect();
    json!(map)
}

#[cfg(test)]
#[path = "einrichtung_nutzung_tests.rs"]
mod tests;
