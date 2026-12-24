//! Vinyls of a tuned car: the list of motifs with their prices and the layers of a build plan.
//!
//! The motifs come from `vinyls.json` (tools/tuning/vinyls.py), so new ones need no code. The
//! five patterns from before the list are drawn by the shader and keep their numbers.

use std::sync::OnceLock;

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use super::tuning::{Bauplan, FARBE_PREIS, farbe_ok};

/// Most layers on one car, and colours per layer.
pub const LAGEN_MAX: usize = 3;
pub const FARBEN_MAX: usize = 3;
/// Race numbers `zahl_0` to `zahl_99`.
const ZAHL: &str = "zahl_";
const ZAHL_PREIS: i64 = 250;
/// The patterns of the first version in the order of their numbers from 1 (`Bauplan::vinyl`):
/// id, German and English name, price, first colour (`""` = light on dark paint and vice versa).
const ALTE: [(&str, &str, &str, i64, &str); 5] = [
    ("rallye", "Rallye", "Rally", 600, ""),
    ("blitz", "Blitz", "Bolt", 900, ""),
    ("flammen", "Flammen", "Flames", 1_400, "#ff6a2a"),
    ("nivo_logo", "Nivo-Logo", "Nivo Logo", 500, ""),
    ("pixel_camo", "Pixel-Camo", "Pixel Camo", 1_100, ""),
];

/// One vinyl on the car, drawn over the layers before it.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Lage {
    pub motiv: String,
    /// `#rrggbb` per colour of the motif; `""` or missing = as designed.
    pub farben: Vec<String>,
}

struct Preise(Vec<(String, i64)>);

fn liste() -> &'static Value {
    static LISTE: OnceLock<Value> = OnceLock::new();
    LISTE.get_or_init(|| {
        serde_json::from_str(include_str!("vinyls.json")).expect("checked by the tests")
    })
}

fn preise() -> &'static Preise {
    static PREISE: OnceLock<Preise> = OnceLock::new();
    PREISE.get_or_init(|| {
        let neue = liste()["motive"].as_array().into_iter().flatten();
        let neue = neue.filter_map(|m| Some((m["id"].as_str()?.to_string(), m["preis"].as_i64()?)));
        let alte = ALTE.iter().map(|a| (a.0.to_string(), a.3));
        Preise(alte.chain(neue).collect())
    })
}

/// Price of motif `id`, `None` if there is no such motif.
fn preis(id: &str) -> Option<i64> {
    if let Some(zahl) = id.strip_prefix(ZAHL) {
        let ok = zahl
            .parse::<u8>()
            .is_ok_and(|n| n < 100 && n.to_string() == zahl);
        return ok.then_some(ZAHL_PREIS);
    }
    preise().0.iter().find(|(i, _)| i == id).map(|(_, p)| *p)
}

/// The list for the workshop and the shader: `vinyls.json` plus the old patterns (`muster`).
pub fn katalog() -> Value {
    let mut out = liste().clone();
    let alte = ALTE.iter().enumerate().map(|(i, a)| {
        json!({"id": a.0, "name_de": a.1, "name_en": a.2, "preis": a.3, "gruppe": "klassiker",
            "farben": [a.4], "muster": i + 1})
    });
    if let Some(motive) = out["motive"].as_array_mut() {
        motive.extend(alte);
    }
    out
}

/// Known motifs, few layers, real colours.
pub(super) fn lagen_ok(lagen: &[Lage]) -> bool {
    lagen.len() <= LAGEN_MAX
        && lagen.iter().all(|l| {
            preis(&l.motiv).is_some()
                && l.farben.len() <= FARBEN_MAX
                && l.farben.iter().all(|f| farbe_ok(f))
        })
}

/// A plan as it is stored now: the one vinyl of older plans becomes the first layer, empty
/// layers are left out.
pub fn umgezogen(mut p: Bauplan) -> Bauplan {
    if let Some(alt) = p.vinyl.checked_sub(1).and_then(|i| ALTE.get(i)) {
        if p.lagen.is_empty() {
            p.lagen.push(Lage {
                motiv: alt.0.to_string(),
                farben: vec![p.vinyl_farbe.clone()],
            });
        }
        p.vinyl = 0;
    }
    if p.vinyl == 0 {
        p.vinyl_farbe.clear();
    }
    p.lagen.retain(|l| !l.motiv.is_empty());
    for l in &mut p.lagen {
        while l.farben.last().is_some_and(|f| f.is_empty()) {
            l.farben.pop();
        }
    }
    p
}

/// What the layers `neu` cost on a car with `alt`: a motif that is already on it is only paid
/// for when its colours change, no matter which layer it moves to.
pub(super) fn kosten(alt: &[Lage], neu: &[Lage]) -> i64 {
    let mut da: Vec<&Lage> = alt.iter().collect();
    let mut summe = 0;
    for l in neu {
        let platz = da
            .iter()
            .position(|d| *d == l)
            .or_else(|| da.iter().position(|d| d.motiv == l.motiv));
        summe += match platz.map(|i| da.remove(i)) {
            Some(d) if d == l => 0,
            Some(_) => FARBE_PREIS,
            None => preis(&l.motiv).unwrap_or(0),
        };
    }
    summe
}

#[cfg(test)]
#[path = "tuning_vinyl_tests.rs"]
mod tests;
