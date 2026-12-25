//! Wallpapers, floors and ceilings: the whole home at once or a single area
//! (`einrichtung_bereiche.rs`). `WohnungStand::wand`, `boden` and `decke` hold for every area
//! without an entry of its own in `WohnungStand::flaechen`. The catalog price is the price of
//! the whole home; a part costs its share of the floor, or of the length of all walls.

use std::collections::BTreeMap;

use serde_json::{Value, json};

use super::einrichtung::WohnungStand;
use super::einrichtung_bereiche::{Bereiche, bereiche};
use super::moebel_katalog as kat;

/// The ceiling as the home was built.
pub const DECKE: &str = "decke_putz";
const ARTEN: [&str; 3] = ["wand", "boden", "decke"];
const MAX_FLAECHEN: usize = 400;

pub type Karte = BTreeMap<String, String>;

/// Surface kind of area key `key`.
fn art_von(key: &str) -> &str {
    key.split(':').next().unwrap_or("")
}

fn standard<'a>(stand: &'a mut WohnungStand, art: &str) -> &'a mut String {
    match art {
        "wand" => &mut stand.wand,
        "boden" => &mut stand.boden,
        _ => &mut stand.decke,
    }
}

/// The surface area `key` shows.
pub fn gilt<'a>(stand: &'a WohnungStand, key: &str) -> &'a str {
    stand.flaechen.get(key).map_or_else(
        || match art_von(key) {
            "wand" => stand.wand.as_str(),
            "boden" => stand.boden.as_str(),
            _ => stand.decke.as_str(),
        },
        String::as_str,
    )
}

/// All areas of kind `art` as (key, size, part of the building).
fn groessen(b: &Bereiche, art: &str) -> Vec<(String, f64, bool)> {
    if art == "wand" {
        return b
            .waende
            .iter()
            .map(|w| (w.key.clone(), w.laenge(), !w.eigen()))
            .collect();
    }
    b.raeume
        .iter()
        .map(|r| (format!("{art}:r{}", r.nr), r.flaeche(), true))
        .collect()
}

/// The areas `ziel` names: `""` = all, `wand:r3` = every wall around room 3 with the own
/// walls facing it, else exactly one.
fn getroffen(b: &Bereiche, ziel: &str, key: &str) -> bool {
    if ziel.is_empty() || ziel == key {
        return true;
    }
    let raum = ziel
        .strip_prefix("wand:r")
        .and_then(|r| r.parse::<usize>().ok());
    raum.is_some() && b.waende.iter().any(|w| w.key == key && w.raum == raum)
}

/// Action `oberflaeche` `{oberflaeche, ziel}`.
pub fn anwenden(stand: &mut WohnungStand, a: &Value, bar: i64) -> Result<(i64, i64), &'static str> {
    let text = |k: &str| a.get(k).and_then(Value::as_str).unwrap_or("");
    let def = kat::oberflaeche_by_id(text("oberflaeche")).ok_or("Unbekannte Oberfläche")?;
    if super::hausraeume::ist(&stand.typ) {
        return Err("Wände, Böden und Decken gehören hier zum Haus");
    }
    let ziel = text("ziel");
    if !ziel.is_empty() && art_von(ziel) != def.art {
        return Err("Das passt hier nicht hin");
    }
    let b = bereiche(stand);
    let alle = groessen(&b, def.art);
    let gemeint: Vec<_> = alle.iter().filter(|f| getroffen(&b, ziel, &f.0)).collect();
    if gemeint.is_empty() {
        return Err("Diese Fläche gibt es nicht");
    }
    let ganz: f64 = alle.iter().filter(|f| f.2).map(|f| f.1).sum();
    let neu: f64 = gemeint
        .iter()
        .filter(|f| gilt(stand, &f.0) != def.id)
        .map(|f| f.1)
        .sum();
    let anteil = (neu / ganz.max(0.01)).min(1.0);
    let preis = (def.preis as f64 * anteil - 1e-6).ceil().max(0.0) as i64;
    if bar < preis {
        return Err("Dafür reicht dein Bargeld nicht");
    }
    if ziel.is_empty() {
        *standard(stand, def.art) = def.id.to_string();
        stand.flaechen.retain(|k, _| art_von(k) != def.art);
        return Ok((preis, 0));
    }
    for (key, _, _) in gemeint {
        if standard(stand, def.art) == def.id {
            stand.flaechen.remove(key);
        } else {
            stand.flaechen.insert(key.clone(), def.id.to_string());
        }
    }
    Ok((preis, 0))
}

/// What the wallpapers, floors and ceilings of `stand` cost.
pub fn bezahlt(stand: &WohnungStand) -> i64 {
    let b = bereiche(stand);
    let mut geld = 0;
    for art in ["wand", "boden", "decke"] {
        let alle = groessen(&b, art);
        let ganz: f64 = alle.iter().filter(|f| f.2).map(|f| f.1).sum();
        let preis = |f: &(String, f64, bool)| {
            let def = kat::oberflaeche_by_id(gilt(stand, &f.0));
            def.map_or(0.0, |o| o.preis as f64) * f.1 / ganz.max(0.01)
        };
        // An own wall came with the paper of the others.
        let eigen = |f: &&(String, f64, bool)| f.2 || stand.flaechen.contains_key(&f.0);
        geld += (alle.iter().filter(eigen).map(preis).sum::<f64>() - 1e-6)
            .ceil()
            .max(0.0) as i64;
    }
    geld
}

/// Whether the surfaces of the two states differ.
pub fn geaendert(a: &WohnungStand, b: &WohnungStand) -> bool {
    a.wand != b.wand || a.boden != b.boden || a.decke != b.decke || a.flaechen != b.flaechen
}

/// Target of the undo step for action `a` and the default surface before it.
pub fn buchungsziel(vorher: &WohnungStand, a: &Value) -> Option<(String, String)> {
    let id = a.get("oberflaeche").and_then(Value::as_str)?;
    let art = kat::oberflaeche_by_id(id)?.art;
    let ziel = match a.get("ziel").and_then(Value::as_str).unwrap_or("") {
        "" => art,
        z => z,
    };
    let alt = match art {
        "wand" => &vorher.wand,
        "boden" => &vorher.boden,
        _ => &vorher.decke,
    };
    Some((format!("oberflaeche:{ziel}"), alt.clone()))
}

/// Takes a surface purchase back: `ziel` without its `oberflaeche:`, `alt` the default
/// surface before, `flaechen` the single areas before.
pub fn zurueck(
    stand: &mut WohnungStand,
    ziel: &str,
    alt: &str,
    flaechen: Option<&Karte>,
) -> Result<(), &'static str> {
    let art = art_von(ziel);
    let alt = kat::oberflaeche_by_id(alt)
        .filter(|o| o.art == art)
        .ok_or("Das lässt sich nicht mehr zurücknehmen")?;
    *standard(stand, art) = alt.id.to_string();
    if let Some(f) = flaechen {
        stand.flaechen = f.clone();
    }
    Ok(())
}

/// Drops the papers of own walls that are gone.
pub fn aufraeumen(stand: &mut WohnungStand) {
    let waende = &stand.waende;
    stand.flaechen.retain(|k, _| {
        let mut teile = k.split(':').skip(1);
        let ort = teile.next().unwrap_or("");
        !ort.starts_with('w') || waende.iter().any(|w| w.uid == ort)
    });
}

/// Stored single areas; broken entries are skipped.
pub fn lesen(v: Option<&Value>) -> Karte {
    let gut = |key: &str, id: &str| {
        let mut teile = key.split(':');
        let art = teile.next().unwrap_or("");
        let ort = teile.next().unwrap_or("");
        let seite = teile.next();
        let nr = ort.strip_prefix(['r', 'w']).unwrap_or("");
        ARTEN.contains(&art)
            && !nr.is_empty()
            && nr.len() <= 9
            && nr.bytes().all(|c| c.is_ascii_digit())
            && seite.is_some() == (art == "wand")
            && seite.is_none_or(|s| !s.is_empty() && s.len() <= 5)
            && teile.next().is_none()
            && kat::oberflaeche_by_id(id).is_some_and(|o| o.art == art)
    };
    v.and_then(Value::as_object)
        .into_iter()
        .flatten()
        .filter_map(|(k, id)| Some((k.clone(), id.as_str()?.to_string())))
        .filter(|(k, id)| gut(k, id))
        .take(MAX_FLAECHEN)
        .collect()
}

/// The surfaces of `stand` alone (the editor shows them before they are bought).
pub fn auszug(stand: &WohnungStand) -> Value {
    json!({
        "wand": stand.wand, "boden": stand.boden, "decke": stand.decke,
        "flaechen": stand.flaechen,
    })
}

#[cfg(test)]
#[path = "einrichtung_flaechen_tests.rs"]
mod tests;
