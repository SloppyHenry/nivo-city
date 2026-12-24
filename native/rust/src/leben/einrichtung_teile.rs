//! The parts of a piece one can press: doors, drawers, taps, hob plates, devices, light
//! switches (`moebel_teile.json`, read from the models by `tools/dev/furniture_parts.py`).
//! `WohnungStand::teile` keeps the controls moved away from how the model stands. A light
//! switch works for its room: the room's own light (`WohnungStand::dunkel`) and every lamp in
//! it. Every home has one beside its door ([`EINGANG`]) without buying any.

use std::collections::BTreeMap;
use std::sync::OnceLock;

use serde::Deserialize;
use serde_json::Value;

use super::einrichtung::{Stueck, WohnungStand};
use super::einrichtung_bereiche as bereiche;
use super::einrichtung_nutzung::{self as nutzung, DUSCHEN, LAMPE, Wirkung};
use super::moebel_katalog as kat;

pub const TABELLE: &str = include_str!("moebel_teile.json");
/// Uid of the light switch beside the entrance, which belongs to the home.
pub const EINGANG: &str = "eingang";
/// Kind of control that switches the light of the room.
const LICHT: &str = "licht";
const WASSER: &str = "wasser";
const WANNE: &str = "wasser_voll";
/// Kind that springs back: only the change counts.
const DRUCK: &str = "druck";
/// Kind that opens and closes; all others go on and off.
const AUF: &str = "auf";
const MAX_RAEUME: usize = 40;
/// A wall piece hangs this far (m) from the middle of its wall's room side.
const IN_DEN_RAUM: f64 = 0.4;

#[derive(Clone, Debug, Deserialize)]
pub struct Griff {
    pub id: String,
    pub art: String,
    /// How the model stands: switched on (or open).
    pub an: bool,
}

/// The controls of every piece.
pub fn griffe() -> &'static BTreeMap<String, Vec<Griff>> {
    static ALLE: OnceLock<BTreeMap<String, Vec<Griff>>> = OnceLock::new();
    ALLE.get_or_init(|| serde_json::from_str(TABELLE).expect("moebel_teile.json"))
}

fn griff(teil: &str, id: &str) -> Option<&'static Griff> {
    griffe().get(teil)?.iter().find(|g| g.id == id)
}

fn stueck<'a>(stand: &'a WohnungStand, uid: &str) -> Option<&'a Stueck> {
    stand.moebel.iter().find(|m| m.uid == uid)
}

/// Whether control `id` of piece `uid` is on (or open).
pub fn ist_an(stand: &WohnungStand, uid: &str, id: &str) -> bool {
    let bewegt = stand
        .teile
        .get(uid)
        .is_some_and(|t| t.iter().any(|x| x == id));
    let grund = stueck(stand, uid)
        .and_then(|m| griff(&m.teil, id))
        .is_some_and(|g| g.an);
    grund != bewegt
}

/// Presses control `id` of piece `uid`; returns what happened: `auf`, `zu`, `an`, `aus`,
/// `gedrueckt`, `licht_an`, `licht_aus`.
pub fn bedienen(
    stand: &mut WohnungStand,
    uid: &str,
    id: &str,
) -> Result<&'static str, &'static str> {
    if uid == EINGANG {
        return Ok(licht(stand, eingangsraum(stand)));
    }
    let m = stueck(stand, uid).ok_or("Das Möbel gibt es nicht mehr")?;
    let g = griff(&m.teil, id).ok_or("Damit kann man nichts machen")?;
    if g.art == LICHT {
        let raum = raum_von(stand, m);
        return Ok(licht(stand, raum));
    }
    umlegen(stand, uid, id);
    stand.rev += 1;
    let an = ist_an(stand, uid, id);
    Ok(match (g.art.as_str(), an) {
        (DRUCK, _) => "gedrueckt",
        (AUF, true) => "auf",
        (AUF, false) => "zu",
        (_, true) => "an",
        (_, false) => "aus",
    })
}

fn umlegen(stand: &mut WohnungStand, uid: &str, id: &str) {
    let liste = stand.teile.entry(uid.to_string()).or_default();
    match liste.iter().position(|x| x == id) {
        Some(i) => {
            liste.remove(i);
        }
        None => liste.push(id.to_string()),
    }
    if liste.is_empty() {
        stand.teile.remove(uid);
    }
}

/// Puts control `id` of `uid` on or off, if the piece has it.
fn stellen(stand: &mut WohnungStand, uid: &str, id: &str, an: bool) {
    let hat = stueck(stand, uid).is_some_and(|m| griff(&m.teil, id).is_some());
    if hat && ist_an(stand, uid, id) != an {
        umlegen(stand, uid, id);
    }
}

/// Takes a shower or a bath in `uid`, or ends it: the water starts with it.
pub fn waschen(
    stand: &mut WohnungStand,
    uid: &str,
    spieler: &str,
    art: &str,
) -> Result<Wirkung, &'static str> {
    let w = nutzung::belegen(stand, uid, spieler, false)?;
    if w == Wirkung::Aufstehen {
        return Ok(w);
    }
    if art == DUSCHEN {
        stellen(stand, uid, WASSER, true);
        return Ok(Wirkung::Duschen);
    }
    stellen(stand, uid, WANNE, true);
    Ok(Wirkung::Baden)
}

/// `spieler` leaves the shower or bath: the shower stops.
pub fn wasser_zu(stand: &mut WohnungStand, spieler: &str) {
    let nass: Vec<String> = stand
        .belegt
        .iter()
        .filter(|(_, p)| *p == spieler)
        .map(|(u, _)| u.clone())
        .collect();
    for uid in nass {
        let dusche = stueck(stand, &uid)
            .and_then(|m| kat::moebel_by_id(&m.teil))
            .is_some_and(|d| nutzung::nutzung(d) == DUSCHEN);
        if dusche {
            stellen(stand, &uid, WASSER, false);
        }
    }
}

/// Room of piece `m`; wall pieces count to the room they face.
fn raum_von(stand: &WohnungStand, m: &Stueck) -> usize {
    let (dx, dz) = match m.wand.as_str() {
        "-x" => (IN_DEN_RAUM, 0.0),
        "+x" => (-IN_DEN_RAUM, 0.0),
        "-z" => (0.0, IN_DEN_RAUM),
        "+z" => (0.0, -IN_DEN_RAUM),
        _ => (0.0, 0.0),
    };
    raum_bei(&bereiche::bereiche(stand), m.x + dx, m.z + dz)
}

/// Room around (`x`, `z`), else the nearest one.
fn raum_bei(alle: &bereiche::Bereiche, x: f64, z: f64) -> usize {
    let weg = |r: &bereiche::Raum| {
        let d = |q: &[f64; 4]| {
            let dx = (q[0] - x).max(x - q[2]).max(0.0);
            let dz = (q[1] - z).max(z - q[3]).max(0.0);
            dx * dx + dz * dz
        };
        r.rects.iter().map(d).fold(f64::INFINITY, f64::min)
    };
    let naechster = alle.raeume.iter().min_by(|a, b| weg(a).total_cmp(&weg(b)));
    naechster.map_or(0, |r| r.nr)
}

fn eingangsraum(stand: &WohnungStand) -> usize {
    let spec = kat::raum(&stand.typ);
    raum_bei(&bereiche::bereiche(stand), spec.tuer_x, spec.tuer_z)
}

/// Light switch of room `raum`: off if anything there is lit by the room itself, else on.
fn licht(stand: &mut WohnungStand, raum: usize) -> &'static str {
    let an = stand.dunkel.contains(&raum);
    let alle = bereiche::bereiche(stand);
    let lampen: Vec<String> = stand
        .moebel
        .iter()
        .filter(|m| kat::moebel_by_id(&m.teil).is_some_and(|d| nutzung::nutzung(d) == LAMPE))
        .filter(|m| raum_bei(&alle, m.x, m.z) == raum)
        .map(|m| m.uid.clone())
        .collect();
    stand.an.retain(|u| !lampen.contains(u));
    stand.dunkel.retain(|r| *r != raum);
    if an {
        let frei = nutzung::MAX_AN.saturating_sub(stand.an.len());
        stand.an.extend(lampen.into_iter().take(frei));
    } else if stand.dunkel.len() < MAX_RAEUME {
        stand.dunkel.push(raum);
    }
    stand.rev += 1;
    if an { "licht_an" } else { "licht_aus" }
}

/// Drops the controls of pieces that are gone or have become another model.
pub fn aufraeumen(stand: &mut WohnungStand) {
    let da: BTreeMap<String, String> = stand
        .moebel
        .iter()
        .map(|m| (m.uid.clone(), m.teil.clone()))
        .collect();
    stand.teile.retain(|uid, liste| {
        liste.retain(|id| da.get(uid).is_some_and(|t| griff(t, id).is_some()));
        !liste.is_empty()
    });
}

/// Stored controls, sanitized (unknown ones go with [`aufraeumen`]).
pub fn lesen(v: Option<&Value>) -> BTreeMap<String, Vec<String>> {
    v.and_then(Value::as_object)
        .into_iter()
        .flatten()
        .filter(|(uid, _)| !uid.is_empty() && uid.len() <= 24)
        .take(400)
        .map(|(uid, l)| {
            let mut ids: Vec<String> = l
                .as_array()
                .into_iter()
                .flatten()
                .filter_map(Value::as_str)
                .filter(|s| !s.is_empty() && s.len() <= 32)
                .take(24)
                .map(str::to_string)
                .collect();
            ids.sort();
            ids.dedup();
            (uid.clone(), ids)
        })
        .filter(|(_, ids)| !ids.is_empty())
        .collect()
}

/// Stored dark rooms, sanitized.
pub fn lesen_dunkel(v: Option<&Value>) -> Vec<usize> {
    let mut out: Vec<usize> = v
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|x| x.as_f64())
        .filter(|x| x.is_finite() && (0.0..200.0).contains(x))
        .map(|x| x as usize)
        .take(MAX_RAEUME)
        .collect();
    out.sort_unstable();
    out.dedup();
    out
}

#[cfg(test)]
#[path = "einrichtung_teile_tests.rs"]
mod tests;
