//! Collecting: a daily offer that changes with the day (a rare piece and two more, 25 % off,
//! one of each per player and day), reward pieces for furnishing goals, and the collection
//! overview (pieces owned per style, trophies). The server passes the day; the rules decide.

use std::collections::BTreeSet;

use serde::Serialize;
use serde_json::{Value, json};

use super::einrichtung::Wohnungen;
use super::einrichtung_ziele::{STUECKE, ZIELE};
use super::moebel_angebot as angebot;
use super::moebel_katalog as kat;
use super::moebel_lager::{self as lager, Lager};

/// Percent of the normal price of the daily offer.
pub const TAGESPREIS: i64 = 75;
/// Pieces on offer per day.
pub const ANZAHL: usize = 3;
/// Cheapest piece that is worth a daily offer (CR).
const MIN_PREIS: i64 = 150;

#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Tageskauf {
    pub tag: i64,
    pub teile: Vec<String>,
}

/// Stored daily purchases per player, sanitized.
pub fn lesen(v: Option<&Value>) -> std::collections::BTreeMap<String, Tageskauf> {
    let mut out = std::collections::BTreeMap::new();
    for (spieler, x) in v.and_then(Value::as_object).into_iter().flatten() {
        let tag = zahl(x.get("tag")).unwrap_or(-1);
        let teile: Vec<String> = x
            .get("teile")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
            .map(str::to_string)
            .take(ANZAHL)
            .collect();
        if tag >= 0 && !spieler.is_empty() && spieler.len() <= 40 {
            out.insert(spieler.clone(), Tageskauf { tag, teile });
        }
    }
    out
}

/// A whole number from JSON; Godot writes whole numbers as `5.0` after a round trip.
fn zahl(v: Option<&Value>) -> Option<i64> {
    let v = v?;
    v.as_i64().or_else(|| v.as_f64().map(|f| f as i64))
}

fn mischen(tag: i64, i: u64) -> u64 {
    let mut x = (tag as u64)
        .wrapping_mul(0x9E37_79B9_7F4A_7C15)
        .wrapping_add(i.wrapping_mul(0xBF58_476D_1CE4_E5B9));
    x ^= x >> 31;
    x = x.wrapping_mul(0x94D0_49BB_1331_11EB);
    x ^ (x >> 29)
}

/// Pieces on offer on day `tag` (days since the epoch): the first is a rare one.
pub fn tagesangebot(tag: i64) -> Vec<String> {
    let alle = angebot::angebote("");
    let selten: Vec<&angebot::Angebot> = alle.iter().filter(|a| a.selten).collect();
    let pool: Vec<&angebot::Angebot> = alle
        .iter()
        .filter(|a| !a.selten && a.preis >= MIN_PREIS)
        .collect();
    let mut out: Vec<String> = Vec::new();
    if !selten.is_empty() {
        out.push(
            selten[(mischen(tag, 0) % selten.len() as u64) as usize]
                .teil
                .clone(),
        );
    }
    let mut i = 1;
    while out.len() < ANZAHL && !pool.is_empty() && i < 64 {
        let t = &pool[(mischen(tag, i) % pool.len() as u64) as usize].teil;
        if !out.contains(t) {
            out.push(t.clone());
        }
        i += 1;
    }
    out
}

/// Price of `teil` in the daily offer.
pub fn tagespreis(teil: &str) -> Option<i64> {
    angebot::angebot(teil).map(|a| a.preis * TAGESPREIS / 100)
}

fn heute<'a>(w: &'a Wohnungen, spieler: &str, tag: i64) -> &'a [String] {
    match w.tageskauf.get(spieler) {
        Some(k) if k.tag == tag => &k.teile,
        _ => &[],
    }
}

/// Checks a `tageskauf` `{teil, tag}`: in today's offer and not yet bought today.
pub fn vorpruefen(w: &Wohnungen, spieler: &str, a: &Value) -> Result<(), &'static str> {
    let teil = a.get("teil").and_then(Value::as_str).unwrap_or("");
    let tag = zahl(a.get("tag")).unwrap_or(-1);
    if tag < 0 || !tagesangebot(tag).iter().any(|t| t == teil) {
        return Err("Das ist heute nicht im Angebot");
    }
    if heute(w, spieler, tag).iter().any(|t| t == teil) {
        return Err("Das hast du heute schon gekauft");
    }
    Ok(())
}

/// Buys one piece of the daily offer into `l`; returns the price.
pub fn kaufen(l: &mut Lager, a: &Value, bar: i64) -> Result<i64, &'static str> {
    let teil = a.get("teil").and_then(Value::as_str).unwrap_or("");
    let farbe = a.get("farbe").and_then(Value::as_str).unwrap_or("standard");
    let preis = tagespreis(teil).ok_or("Das gibt es nicht zu kaufen")?;
    if preis > bar {
        return Err("Dafür reicht dein Bargeld nicht");
    }
    if !lager::legen(l, teil, farbe, 1) {
        return Err("Dein Möbellager ist voll");
    }
    Ok(preis)
}

/// Remembers the purchase of today.
pub fn merken(w: &mut Wohnungen, spieler: &str, a: &Value) {
    let tag = zahl(a.get("tag")).unwrap_or(0);
    let teil = a
        .get("teil")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_string();
    let k = w.tageskauf.entry(spieler.to_string()).or_default();
    if k.tag != tag {
        *k = Tageskauf {
            tag,
            teile: Vec::new(),
        };
    }
    k.teile.push(teil);
}

/// Daily offer, collection overview and trophies of `spieler` on day `tag`.
pub fn uebersicht(w: &Wohnungen, spieler: &str, tag: i64) -> Value {
    let gekauft = heute(w, spieler, tag);
    let heute_liste: Vec<Value> = tagesangebot(tag)
        .iter()
        .filter_map(|t| angebot::angebot(t))
        .map(|a| {
            json!({
                "teil": a.teil, "name": a.name, "stil": a.stil, "selten": a.selten,
                "normal": a.preis, "preis": a.preis * TAGESPREIS / 100,
                "gekauft": gekauft.contains(&a.teil),
            })
        })
        .collect();
    let mut hat: BTreeSet<String> = BTreeSet::new();
    for p in w.lager.get(spieler).into_iter().flatten() {
        hat.insert(p.teil.clone());
    }
    for (schluessel, st) in &w.eintraege {
        if super::wohnung_raum::spieler_von(schluessel) == spieler {
            hat.extend(st.moebel.iter().map(|m| m.teil.clone()));
        }
    }
    let sammelbar: Vec<&kat::MoebelDef> = kat::katalog()
        .iter()
        .filter(|d| d.preis > 0 && !d.id.ends_with("_schrott"))
        .collect();
    let mut stile: Vec<String> = sammelbar.iter().map(|d| d.stil.clone()).collect();
    stile.sort();
    stile.dedup();
    let nach_stil: Vec<Value> = stile
        .iter()
        .map(|s| {
            let alle = sammelbar.iter().filter(|d| &d.stil == s);
            let (gesamt, da) =
                alle.fold((0, 0), |(g, b), d| (g + 1, b + hat.contains(&d.id) as i64));
            json!({"stil": s, "besessen": da, "gesamt": gesamt})
        })
        .collect();
    let schon = w.ziele.get(spieler).cloned().unwrap_or_default();
    let trophaeen: Vec<Value> = STUECKE
        .iter()
        .filter_map(|(id, teil)| {
            let name = ZIELE.iter().find(|z| z.0 == *id)?.1;
            let stueck = kat::moebel_by_id(teil)?.name.clone();
            Some(json!({
                "id": id, "name": name, "teil": teil, "stueck": stueck,
                "erreicht": schon.iter().any(|s| s == id),
            }))
        })
        .collect();
    json!({
        "tagesangebot": heute_liste,
        "stile": nach_stil,
        "besessen": sammelbar.iter().filter(|d| hat.contains(&d.id)).count(),
        "gesamt": sammelbar.len(),
        "trophaeen": trophaeen,
    })
}

#[cfg(test)]
#[path = "einrichtung_sammeln_tests.rs"]
mod tests;
