//! Music: radio stations and the player's own music player (player section `musik`),
//! docs/concepts/MUSIK.md.
//!
//! The catalog (`resources/musik/katalog.json`) lists stations and tracks; the audio files are
//! fetched from `basis_url` on demand. A station in radio mode plays "live": its order and
//! position follow from the wall clock alone, so everyone tuned in hears the same. In list mode
//! the player picks, skips and seeks like in a music app. Nothing ticks: [`fortschreiben`]
//! settles the elapsed time whenever someone looks. Times are Unix milliseconds.

use std::sync::LazyLock;

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

pub const FEHLER_UNGUELTIG: &str = "Diese Musik-Aktion ist ungültig";
pub const FEHLER_RADIO: &str = "Im Radio läuft, was läuft: wechsle zur Mediathek";
pub const FEHLER_LEER: &str = "Hier gibt es noch keine Titel";

/// Pseudo station of the player's favourite tracks (list mode only).
pub const FAVORITEN: &str = "favoriten";
const MAX_FAVORITEN: usize = 300;
/// Start of the radio clock (2026-01-01 00:00 UTC): rounds are counted from here.
const RADIO_EPOCHE_MS: i64 = 1_767_225_600_000;

#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
pub struct Titel {
    pub id: String,
    pub titel: String,
    pub kuenstler: String,
    pub dauer_ms: i64,
    /// Path below `basis_url`.
    pub datei: String,
    pub lizenz: String,
    pub quelle: String,
}

#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
pub struct Sender {
    pub id: String,
    pub name: String,
    pub genre: String,
    pub beschreibung: String,
    /// Accent colour of the station in the app (#rrggbb).
    pub farbe: String,
    pub titel: Vec<String>,
}

#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
pub struct Katalog {
    pub version: u32,
    pub basis_url: String,
    pub sender: Vec<Sender>,
    pub titel: Vec<Titel>,
}

impl Katalog {
    pub fn titel(&self, id: &str) -> Option<&Titel> {
        self.titel.iter().find(|t| t.id == id)
    }

    pub fn sender(&self, id: &str) -> Option<&Sender> {
        self.sender.iter().find(|s| s.id == id)
    }

    fn dauer(&self, id: &str) -> i64 {
        self.titel(id).map_or(0, |t| t.dauer_ms.max(1))
    }
}

pub static KATALOG: LazyLock<Katalog> = LazyLock::new(|| {
    serde_json::from_str(include_str!("../../../../resources/musik/katalog.json"))
        .expect("resources/musik/katalog.json is broken")
});

/// The player's music section.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
#[serde(default)]
pub struct Musik {
    /// "radio" or "liste".
    pub modus: String,
    pub sender: String,
    /// Current track; "" before the first start.
    pub titel: String,
    /// Position in the track at `seit_ms`.
    pub pos_ms: i64,
    pub seit_ms: i64,
    pub spielt: bool,
    /// Where it sounds: "pc" or "handy".
    pub ausgabe: String,
    /// 0 to 100.
    pub lautstaerke: i64,
    pub zufall: bool,
    /// The character wears headphones: music sounds on foot too. Put on when the phone starts
    /// the music, taken off when the phone pauses it. In a vehicle the car radio plays anyway.
    pub kopfhoerer: bool,
    /// The stereo of the tuned car is turned up: others hear it too (`auto_musik.rs`).
    pub laut: bool,
    pub favoriten: Vec<String>,
    /// Seed of the shuffled order in list mode.
    pub mischung: u64,
}

impl Default for Musik {
    fn default() -> Musik {
        Musik {
            modus: "radio".into(),
            sender: KATALOG
                .sender
                .first()
                .map_or(String::new(), |s| s.id.clone()),
            titel: String::new(),
            pos_ms: 0,
            seit_ms: 0,
            spielt: true,
            ausgabe: "pc".into(),
            lautstaerke: 80,
            zufall: false,
            kopfhoerer: false,
            laut: false,
            favoriten: Vec::new(),
            mischung: 1,
        }
    }
}

/// Godot's JSON turns whole numbers into floats (`5.0`); turns them back so they read as
/// integers.
pub fn ganzzahlen(v: &mut Value) {
    match v {
        Value::Number(n) => {
            if let Some(f) = n.as_f64().filter(|f| f.fract() == 0.0 && f.abs() < 9.0e15)
                && n.as_i64().is_none()
            {
                *v = json!(f as i64);
            }
        }
        Value::Array(a) => a.iter_mut().for_each(ganzzahlen),
        Value::Object(o) => o.values_mut().for_each(ganzzahlen),
        _ => {}
    }
}

/// A stored section, read leniently: unknown stations, tracks and values fall back.
pub fn lesen(raw: &Value, k: &Katalog) -> Musik {
    let mut m: Musik = serde_json::from_value(raw.clone()).unwrap_or_default();
    let d = Musik::default();
    if !["radio", "liste"].contains(&m.modus.as_str()) {
        m.modus = d.modus.clone();
    }
    let favoriten_ok = m.modus == "liste" && m.sender == FAVORITEN;
    if k.sender(&m.sender).is_none() && !favoriten_ok {
        m.sender = k.sender.first().map_or(String::new(), |s| s.id.clone());
        m.titel.clear();
    }
    if !["pc", "handy"].contains(&m.ausgabe.as_str()) {
        m.ausgabe = d.ausgabe;
    }
    m.lautstaerke = m.lautstaerke.clamp(0, 100);
    m.favoriten.retain(|t| k.titel(t).is_some());
    m.favoriten.dedup();
    m.favoriten.truncate(MAX_FAVORITEN);
    if !m.titel.is_empty() && k.titel(&m.titel).is_none() {
        m.titel.clear();
    }
    m.pos_ms = m.pos_ms.max(0);
    m
}

// ---------------------------------------------------------------- order

/// FNV-1a, stable across versions and platforms (the order must be the same everywhere).
fn hash(text: &str, zahl: u64) -> u64 {
    let mut h: u64 = 0xcbf2_9ce4_8422_2325;
    for b in text.bytes().chain(zahl.to_le_bytes()) {
        h ^= u64::from(b);
        h = h.wrapping_mul(0x0100_0000_01b3);
    }
    h
}

/// Fisher-Yates with xorshift64, seeded.
fn mischen(liste: &mut [String], seed: u64) {
    let mut x = seed | 1;
    for i in (1..liste.len()).rev() {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        liste.swap(i, (x % (i as u64 + 1)) as usize);
    }
}

/// The tracks a station or the favourites play, in list order.
fn liste(m: &Musik, k: &Katalog) -> Vec<String> {
    let mut l: Vec<String> = if m.sender == FAVORITEN {
        m.favoriten.clone()
    } else {
        k.sender(&m.sender).map_or(Vec::new(), |s| s.titel.clone())
    };
    l.retain(|t| k.titel(t).is_some());
    if m.zufall {
        mischen(&mut l, hash(&m.sender, m.mischung));
    }
    l
}

/// What a station plays at `jetzt_ms`: track and position. Every round is a fresh shuffle.
pub fn live(sender: &Sender, k: &Katalog, jetzt_ms: i64) -> Option<(String, i64)> {
    let titel: Vec<String> = sender
        .titel
        .iter()
        .filter(|t| k.titel(t).is_some())
        .cloned()
        .collect();
    let runde: i64 = titel.iter().map(|t| k.dauer(t)).sum();
    if runde <= 0 {
        return None;
    }
    let t = (jetzt_ms - RADIO_EPOCHE_MS).rem_euclid(runde);
    let nummer = (jetzt_ms - RADIO_EPOCHE_MS).div_euclid(runde) as u64;
    let mut reihe = titel;
    mischen(&mut reihe, hash(&sender.id, nummer));
    let mut rest = t;
    for id in reihe {
        let d = k.dauer(&id);
        if rest < d {
            return Some((id, rest));
        }
        rest -= d;
    }
    None
}

// ---------------------------------------------------------------- playback

/// Position of the running track at `jetzt_ms`.
pub fn position(m: &Musik, jetzt_ms: i64) -> i64 {
    if m.spielt {
        m.pos_ms + (jetzt_ms - m.seit_ms).max(0)
    } else {
        m.pos_ms
    }
}

fn setzen(m: &mut Musik, titel: String, pos_ms: i64, jetzt_ms: i64) {
    m.titel = titel;
    m.pos_ms = pos_ms.max(0);
    m.seit_ms = jetzt_ms;
}

/// Tunes into the live programme of the station.
fn radio_holen(m: &mut Musik, k: &Katalog, jetzt_ms: i64) -> Result<(), &'static str> {
    let s = k.sender(&m.sender).ok_or(FEHLER_UNGUELTIG)?;
    let (titel, pos) = live(s, k, jetzt_ms).ok_or(FEHLER_LEER)?;
    setzen(m, titel, pos, jetzt_ms);
    Ok(())
}

/// Settles the time since the last look: finished tracks give way to the next ones.
/// Returns true when the track changed.
pub fn fortschreiben(m: &mut Musik, k: &Katalog, jetzt_ms: i64) -> bool {
    let vorher = m.titel.clone();
    if m.modus == "radio" {
        if m.spielt || m.titel.is_empty() {
            let _ = radio_holen(m, k, jetzt_ms);
        }
        return m.titel != vorher;
    }
    let l = liste(m, k);
    if l.is_empty() {
        return false;
    }
    let mut i = l.iter().position(|t| *t == m.titel).unwrap_or(0);
    if m.titel.is_empty() || !l.contains(&m.titel) {
        setzen(m, l[0].clone(), 0, jetzt_ms);
        i = 0;
    }
    if !m.spielt {
        return m.titel != vorher;
    }
    let mut pos = position(m, jetzt_ms);
    let runde: i64 = l.iter().map(|t| k.dauer(t)).sum();
    if pos >= k.dauer(&l[i]) && runde > 0 {
        pos = (pos - k.dauer(&l[i])) % runde;
        i = (i + 1) % l.len();
        while pos >= k.dauer(&l[i]) {
            pos -= k.dauer(&l[i]);
            i = (i + 1) % l.len();
        }
        setzen(m, l[i].clone(), pos, jetzt_ms);
    }
    m.titel != vorher
}

fn text<'a>(a: &'a Value, key: &str) -> Result<&'a str, &'static str> {
    a[key].as_str().ok_or(FEHLER_UNGUELTIG)
}

fn schritt(m: &mut Musik, k: &Katalog, vor: bool, jetzt_ms: i64) -> Result<(), &'static str> {
    if m.modus == "radio" {
        return Err(FEHLER_RADIO);
    }
    let l = liste(m, k);
    if l.is_empty() {
        return Err(FEHLER_LEER);
    }
    let i = l.iter().position(|t| *t == m.titel).unwrap_or(0);
    // "Back" restarts the track first, like every music app.
    if !vor && position(m, jetzt_ms) > 3000 {
        let titel = m.titel.clone();
        setzen(m, titel, 0, jetzt_ms);
        return Ok(());
    }
    let n = if vor {
        (i + 1) % l.len()
    } else {
        (i + l.len() - 1) % l.len()
    };
    setzen(m, l[n].clone(), 0, jetzt_ms);
    Ok(())
}

/// Applies a change `{aktion, …}` from the PC or the phone (`vom_handy` true, set by the
/// server); invalid changes leave `m` as it was. Starting music on the phone (or skipping and
/// moving running music) puts the headphones on, pausing it there takes them off.
pub fn aendern(m: &mut Musik, k: &Katalog, a: &Value, jetzt_ms: i64) -> Result<(), &'static str> {
    fortschreiben(m, k, jetzt_ms);
    let mut neu = m.clone();
    let aktion = text(a, "aktion")?;
    if a["vom_handy"] == json!(true) {
        match aktion {
            "spielen" | "sender" | "titel" => neu.kopfhoerer = true,
            // Skipping or moving running music to the other device: still listening.
            "weiter" | "zurueck" | "springen" | "ausgabe" if neu.spielt => neu.kopfhoerer = true,
            "pause" => neu.kopfhoerer = false,
            _ => {}
        }
    }
    match aktion {
        "sender" => {
            let id = text(a, "sender")?;
            let modus = a["modus"].as_str().unwrap_or(&neu.modus).to_string();
            if !["radio", "liste"].contains(&modus.as_str())
                || (k.sender(id).is_none() && !(id == FAVORITEN && modus == "liste"))
            {
                return Err(FEHLER_UNGUELTIG);
            }
            neu.sender = id.into();
            neu.modus = modus;
            neu.spielt = true;
            neu.titel.clear();
            if neu.modus == "radio" {
                radio_holen(&mut neu, k, jetzt_ms)?;
            } else {
                let l = liste(&neu, k);
                setzen(
                    &mut neu,
                    l.first().cloned().ok_or(FEHLER_LEER)?,
                    0,
                    jetzt_ms,
                );
            }
        }
        "titel" => {
            let id = text(a, "titel")?;
            let sender = a["sender"].as_str().unwrap_or(&neu.sender).to_string();
            if k.sender(&sender).is_none() && sender != FAVORITEN {
                return Err(FEHLER_UNGUELTIG);
            }
            neu.sender = sender;
            neu.modus = "liste".into();
            if !liste(&neu, k).iter().any(|t| t == id) {
                return Err(FEHLER_UNGUELTIG);
            }
            neu.spielt = true;
            setzen(&mut neu, id.into(), 0, jetzt_ms);
        }
        "spielen" | "pause" => {
            let spielen = aktion == "spielen";
            if spielen == neu.spielt {
                *m = neu;
                return Ok(());
            }
            neu.pos_ms = position(&neu, jetzt_ms);
            neu.seit_ms = jetzt_ms;
            neu.spielt = spielen;
            if spielen && neu.modus == "radio" {
                radio_holen(&mut neu, k, jetzt_ms)?;
            }
        }
        "kopfhoerer" => neu.kopfhoerer = a["an"].as_bool().ok_or(FEHLER_UNGUELTIG)?,
        "laut" => neu.laut = a["an"].as_bool().ok_or(FEHLER_UNGUELTIG)?,
        "weiter" => schritt(&mut neu, k, true, jetzt_ms)?,
        "zurueck" => schritt(&mut neu, k, false, jetzt_ms)?,
        "springen" => {
            if neu.modus == "radio" {
                return Err(FEHLER_RADIO);
            }
            let pos = a["pos_ms"].as_i64().ok_or(FEHLER_UNGUELTIG)?;
            let dauer = k.dauer(&neu.titel);
            let titel = neu.titel.clone();
            setzen(
                &mut neu,
                titel,
                pos.clamp(0, (dauer - 500).max(0)),
                jetzt_ms,
            );
        }
        "ausgabe" => {
            let wo = text(a, "ausgabe")?;
            if !["pc", "handy"].contains(&wo) {
                return Err(FEHLER_UNGUELTIG);
            }
            neu.ausgabe = wo.into();
        }
        "lautstaerke" => {
            let w = a["wert"].as_i64().ok_or(FEHLER_UNGUELTIG)?;
            if !(0..=100).contains(&w) {
                return Err(FEHLER_UNGUELTIG);
            }
            neu.lautstaerke = w;
        }
        "zufall" => {
            neu.zufall = a["an"].as_bool().ok_or(FEHLER_UNGUELTIG)?;
            neu.mischung = neu.mischung.wrapping_add(1).max(1);
        }
        "favorit" => {
            let id = text(a, "titel")?;
            let an = a["an"].as_bool().ok_or(FEHLER_UNGUELTIG)?;
            if k.titel(id).is_none() {
                return Err(FEHLER_UNGUELTIG);
            }
            neu.favoriten.retain(|t| t != id);
            if an {
                if neu.favoriten.len() >= MAX_FAVORITEN {
                    return Err("Höchstens 300 Lieblingstitel");
                }
                neu.favoriten.insert(0, id.into());
            }
        }
        _ => return Err(FEHLER_UNGUELTIG),
    }
    *m = neu;
    Ok(())
}

/// Where the player is, for the music: `fahrzeug` (car or taxi), `wohnung` (own apartment),
/// a building key `group/model` (indoors) or "" (outdoors on foot).
pub const FAHRZEUG: &str = "fahrzeug";
pub const WOHNUNG: &str = "wohnung";
/// `radio:<station>`: a home whose radio is on (`einrichtung_nutzung.rs`); everyone in the
/// room hears that station live instead of their own music.
pub const RADIO: &str = "radio:";

/// true when the PC plays the player's own music: running, not handed to the phone, and
/// either the radio is at hand (vehicle, own apartment) or headphones are on.
pub fn hoerbar(m: &Musik, ort: &str) -> bool {
    m.spielt && m.ausgabe == "pc" && (ort == FAHRZEUG || ort == WOHNUNG || m.kopfhoerer)
}

/// true when the figure wears headphones: music runs for it, on this PC or on the phone, and
/// no loudspeaker plays it (vehicle, own apartment, a room radio).
pub fn traegt_kopfhoerer(m: &Musik, ort: &str) -> bool {
    m.spielt
        && (m.kopfhoerer || m.ausgabe == "handy")
        && ort != FAHRZEUG
        && ort != WOHNUNG
        && !ort.starts_with(RADIO)
}

#[derive(Deserialize)]
struct Innenraum {
    #[serde(default)]
    art: String,
    #[serde(default)]
    moebel: String,
}

/// Interior kinds of the buildings (generated list, hand entries win).
static INNENRAEUME: LazyLock<std::collections::HashMap<String, (String, String)>> =
    LazyLock::new(|| {
        let mut out = std::collections::HashMap::new();
        for text in [
            include_str!("../../../../resources/interiors/gebaeude.json"),
            include_str!("../../../../resources/interiors/innenraeume.json"),
        ] {
            let v: Value = serde_json::from_str(text).unwrap_or(Value::Null);
            for (key, e) in v.as_object().into_iter().flatten() {
                if let Ok(i) = serde_json::from_value::<Innenraum>(e.clone()) {
                    out.insert(key.clone(), (i.art, i.moebel));
                }
            }
        }
        out
    });

/// Power station, its ruin and wind turbines: machines are at work there, or nobody at all; no music.
const WERKE: [&str; 3] = ["kraftwerk/", "ruine/", "arbeit/windkraftanlage"];

/// The station that plays quietly in a public building, None for homes and stairwells.
pub fn ort_sender(gebaeude: &str) -> Option<&'static str> {
    let key = gebaeude.split('@').next().unwrap_or("");
    if let Some(id) = crate::sim::nightlife::station(key) {
        return Some(id);
    }
    if WERKE.iter().any(|w| key.starts_with(w)) {
        return None;
    }
    let (art, moebel) = INNENRAEUME.get(key)?;
    let name = key.rsplit('/').next().unwrap_or("");
    if ["kino"].iter().any(|n| name.contains(n)) {
        return Some("kino");
    }
    if ["arcade", "spielhalle"].iter().any(|n| name.contains(n)) {
        return Some("pixelpark");
    }
    match (art.as_str(), moebel.as_str()) {
        ("lokal", _) | (_, "lokal") => Some("blaue_stunde"),
        ("laden", _) | (_, "laden") => Some("nachtschicht"),
        ("dienst", _) => Some("klavierbar"),
        _ => None,
    }
}

/// Background music of a public building at `jetzt_ms`: the live programme of its station.
fn hintergrund(k: &Katalog, ort: &str, jetzt_ms: i64) -> Option<Value> {
    let id = ort.strip_prefix(RADIO).or_else(|| ort_sender(ort))?;
    let s = k.sender(id)?;
    let (id, pos) = live(s, k, jetzt_ms)?;
    let t = k.titel(&id)?;
    Some(json!({
        "sender": s.id, "sender_name": s.name, "laeuft": t, "position_ms": pos,
        "url": format!("{}{}", k.basis_url, t.datei), "rest_ms": (t.dauer_ms - pos).max(0),
    }))
}

/// What PC and phone need to play and show: the stored section plus the running track,
/// its position at `jetzt_ms`, the ms until it ends (0 while paused), `hoerbar`,
/// `traegt_kopfhoerer` and, in a public building while the own music is not heard, `hintergrund` (its quiet music).
pub fn ansicht(m: &Musik, k: &Katalog, jetzt_ms: i64, ort: &str) -> Value {
    let mut out = json!(m);
    let eigene = hoerbar(m, ort);
    out["hoerbar"] = json!(eigene);
    out["ort"] = json!(ort);
    out["traegt_kopfhoerer"] = json!(traegt_kopfhoerer(m, ort));
    if !eigene && let Some(h) = hintergrund(k, ort, jetzt_ms) {
        out["hintergrund"] = h;
    }
    let pos = position(m, jetzt_ms);
    out["jetzt_ms"] = json!(jetzt_ms);
    out["position_ms"] = json!(pos);
    if let Some(t) = k.titel(&m.titel) {
        out["laeuft"] = json!(t);
        out["url"] = json!(format!("{}{}", k.basis_url, t.datei));
        out["rest_ms"] = json!(if m.spielt {
            (t.dauer_ms - pos).max(0)
        } else {
            0
        });
    }
    out["sender_name"] = json!(if m.sender == FAVORITEN {
        "Lieblingstitel"
    } else {
        k.sender(&m.sender).map_or("", |s| s.name.as_str())
    });
    out
}

/// The station [schritt] places after (negative: before) [id] in the catalog, wrapping around;
/// the first one for an unknown id. Used by the car radio's dial.
pub fn nachbar_sender<'a>(k: &'a Katalog, id: &str, schritt: i64) -> Option<&'a Sender> {
    let n = k.sender.len() as i64;
    if n == 0 {
        return None;
    }
    let i = k
        .sender
        .iter()
        .position(|s| s.id == id)
        .map_or(-schritt.signum().min(0), |i| i as i64);
    k.sender.get((i + schritt).rem_euclid(n) as usize)
}

/// The catalog for the app: stations and tracks, with the base URL.
pub fn katalog_json(k: &Katalog) -> Value {
    json!(k)
}

#[cfg(test)]
#[path = "musik_tests.rs"]
mod tests;
