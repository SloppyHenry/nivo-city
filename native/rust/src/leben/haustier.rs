//! Pets of a player: kinds as data (`haustiere.json`), owned animals and their needs.
//!
//! Pure logic without Godot types (`cargo test`). Needs never tick: hunger and affection are
//! stored with the time they were true and settled when someone looks ([`abrechnen`]). No pet
//! ever dies or runs away; a neglected one is only hungry or sad. Actions live in
//! `haustier_aktion.rs`, the Godot binding in `haustier_node.rs`.

use std::sync::LazyLock;

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

/// Most pets one player keeps.
pub const MAX_TIERE: usize = 3;
/// Longest pet name (characters).
pub const NAME_MAX: usize = 16;
/// Need scale: 0 = full / unloved, 100 = starving / loved.
pub const VOLL: f64 = 100.0;
/// Hours a pet at home needs to lose all affection; along with its owner it loses none.
pub const ZUNEIGUNG_STUNDEN: i64 = 30;
/// From this hunger a pet counts as hungry, below this affection as sad.
pub const HUNGRIG_AB: f64 = 60.0;
pub const TRAURIG_UNTER: f64 = 30.0;
/// Values of a freshly adopted pet.
const START_HUNGER: f64 = 20.0;
const START_ZUNEIGUNG: f64 = 60.0;

/// How a kind goes out with its owner.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Deserialize, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Mitnahme {
    /// On the leash (needs the item `leine`).
    Leine,
    /// Follows on its own, close by.
    Frei,
    /// Sits on the shoulder.
    Schulter,
}

#[derive(Debug, Deserialize, Serialize)]
pub struct ArtDef {
    pub id: String,
    pub name: String,
    /// Adoption fee in CR.
    pub preis: i64,
    /// Body scale relative to the citizens' dog.
    pub groesse: f64,
    /// Walking pace relative to the owner.
    pub tempo: f64,
    pub mitnahme: Mitnahme,
    /// May live in the apartment; otherwise it waits in front of the house.
    pub wohnung: bool,
    /// Hours from full to starving.
    pub satt_stunden: i64,
    /// Quirk of the walk (`pet_walk.rs`).
    pub eigenheit: String,
    /// Sound id for the game.
    pub laut: String,
    /// Fur colour names; the game maps them onto its palette.
    pub felle: Vec<String>,
}

pub static ARTEN: LazyLock<Vec<ArtDef>> = LazyLock::new(|| {
    serde_json::from_str(include_str!("haustiere.json"))
        .expect("haustiere.json is checked by tests")
});

pub fn art(id: &str) -> Option<&'static ArtDef> {
    ARTEN.iter().find(|a| a.id == id)
}

/// Where a pet is.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Deserialize, Serialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum Ort {
    #[default]
    Daheim,
    Dabei,
}

/// One owned pet. `hunger` and `zuneigung` were true at time `stand`.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Haustier {
    pub id: String,
    pub art: String,
    pub name: String,
    pub fell: usize,
    pub ort: Ort,
    pub hunger: f64,
    pub zuneigung: f64,
    pub stand: i64,
    pub seit: i64,
}

impl Haustier {
    pub fn neu(id: String, art: &ArtDef, name: String, fell: usize, jetzt: i64) -> Haustier {
        Haustier {
            id,
            art: art.id.clone(),
            name,
            fell,
            ort: Ort::Daheim,
            hunger: START_HUNGER,
            zuneigung: START_ZUNEIGUNG,
            stand: jetzt,
            seit: jetzt,
        }
    }

    pub fn def(&self) -> &'static ArtDef {
        art(&self.art).expect("only known kinds are read")
    }
}

/// The player section `tiere`.
#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Tiere {
    pub liste: Vec<Haustier>,
    /// Counter for the next id, so a given-away pet's id is never reused.
    pub naechste: u32,
}

impl Tiere {
    pub fn finden(&mut self, id: &str) -> Option<&mut Haustier> {
        self.liste.iter_mut().find(|t| t.id == id)
    }

    /// The pet that is out with its owner, if any.
    pub fn dabei(&self) -> Option<&Haustier> {
        self.liste.iter().find(|t| t.ort == Ort::Dabei)
    }
}

/// Mood shown to the player.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Laune {
    Froh,
    Zufrieden,
    Hungrig,
    Traurig,
}

/// Brings hunger and affection up to `jetzt`.
pub fn abrechnen(t: &mut Haustier, jetzt: i64) {
    let stunden = (jetzt - t.stand).max(0) as f64 / 3600.0;
    t.stand = t.stand.max(jetzt);
    t.hunger = (t.hunger + stunden * VOLL / t.def().satt_stunden.max(1) as f64).min(VOLL);
    if t.ort == Ort::Daheim {
        t.zuneigung = (t.zuneigung - stunden * VOLL / ZUNEIGUNG_STUNDEN as f64).max(0.0);
    }
}

pub fn alle_abrechnen(tiere: &mut Tiere, jetzt: i64) {
    for t in &mut tiere.liste {
        abrechnen(t, jetzt);
    }
}

pub fn laune(t: &Haustier) -> Laune {
    if t.hunger >= HUNGRIG_AB {
        Laune::Hungrig
    } else if t.zuneigung < TRAURIG_UNTER {
        Laune::Traurig
    } else if t.zuneigung >= 75.0 && t.hunger < 30.0 {
        Laune::Froh
    } else {
        Laune::Zufrieden
    }
}

/// The section for the player's own screens: settled values, mood and kind data.
pub fn ansicht(tiere: &Tiere, jetzt: i64) -> Value {
    let mut jetzt_tiere = tiere.clone();
    alle_abrechnen(&mut jetzt_tiere, jetzt);
    let liste: Vec<Value> = jetzt_tiere
        .liste
        .iter()
        .map(|t| {
            let mut v = json!(t);
            v["laune"] = json!(laune(t));
            v["art_name"] = json!(t.def().name);
            v["fell_name"] = json!(t.def().felle.get(t.fell));
            v["mitnahme"] = json!(t.def().mitnahme);
            v["wohnung"] = json!(t.def().wohnung);
            v
        })
        .collect();
    json!({"liste": liste, "max": MAX_TIERE})
}

/// What other players see: the pet along {art, fell, name}; null without one.
pub fn gezeigt(tiere: &Tiere) -> Value {
    tiere.dabei().map_or(
        Value::Null,
        |t| json!({"art": t.art, "fell": t.def().felle.get(t.fell), "name": t.name}),
    )
}

/// Whether `name` is a usable pet name (letters, digits, space, hyphen).
pub fn name_ok(name: &str) -> bool {
    let n = name.chars().count();
    (1..=NAME_MAX).contains(&n)
        && name.trim() == name
        && name
            .chars()
            .all(|c| c.is_alphanumeric() || c == ' ' || c == '-')
}

/// Reads a stored section; Godot writes numbers as floats, broken entries are dropped.
pub fn lesen(v: &Value, jetzt: i64) -> Tiere {
    let mut out = Tiere {
        liste: Vec::new(),
        naechste: v
            .get("naechste")
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            .clamp(0.0, 1e9) as u32,
    };
    let liste = v.get("liste").and_then(Value::as_array);
    for raw in liste.map_or(&[][..], Vec::as_slice) {
        if out.liste.len() >= MAX_TIERE {
            break;
        }
        if let Some(t) = tier(raw, jetzt).filter(|t| !out.liste.iter().any(|o| o.id == t.id)) {
            out.liste.push(t);
        }
    }
    // Only one pet can be along.
    let mut along = false;
    for t in &mut out.liste {
        if t.ort == Ort::Dabei && std::mem::replace(&mut along, true) {
            t.ort = Ort::Daheim;
        }
    }
    out
}

fn tier(v: &Value, jetzt: i64) -> Option<Haustier> {
    let text = |k: &str| v.get(k).and_then(Value::as_str).map(str::to_string);
    let zahl = |k: &str| v.get(k).and_then(Value::as_f64).filter(|f| f.is_finite());
    let def = art(&text("art")?)?;
    let name = text("name").filter(|n| name_ok(n))?;
    let id = text("id").filter(|i| !i.is_empty() && i.len() <= 12)?;
    let fell = (zahl("fell").unwrap_or(0.0).max(0.0) as usize).min(def.felle.len() - 1);
    let ort =
        serde_json::from_value(v.get("ort").cloned().unwrap_or(Value::Null)).unwrap_or_default();
    Some(Haustier {
        id,
        art: def.id.clone(),
        name,
        fell,
        ort,
        hunger: zahl("hunger").unwrap_or(0.0).clamp(0.0, VOLL),
        zuneigung: zahl("zuneigung").unwrap_or(50.0).clamp(0.0, VOLL),
        stand: (zahl("stand").unwrap_or(jetzt as f64) as i64).min(jetzt),
        seit: zahl("seit").unwrap_or(jetzt as f64) as i64,
    })
}

#[cfg(test)]
#[path = "haustier_tests.rs"]
mod tests;
