//! Moves the players' homes along when the map or its buildings changed.
//!
//! A home is stored under the id of its house (`group/model@x,z`), which holds the model and
//! the rounded place. A house that was shifted, replaced or taken away leaves an id behind
//! that no building carries any more. When a world or save is loaded, every such home gets a
//! house of today: first the same model close by (the house only moved) or in the quarter,
//! otherwise the nearest one with room. Assigned homes keep everything but the id; bought apartments also
//! keep their tenant and, through `Eigentum::wert`, price and rent. An apartment that a rebuilt
//! house no longer has while no other one is free is paid back in full (`abloesung.rs`).
//! Nothing else is ever deleted: without a fitting house the entry stays as it is and the log
//! says so.
//!
//! Homes in a house that holds no apartments any more (`hausart`: hotels, the
//! hospital, ...) move the same way, although the house itself still stands.
//!
//! A world whose ids are all known comes back unchanged, so a second load does nothing.

use std::collections::{BTreeMap, BTreeSet};

use serde::Serialize;
use serde_json::{Value, json};

use super::abloesung;
use super::einpassen;
use super::einrichtung::Wohnungen;
use super::wohnen::{self, Haus};
use super::{Leben, wohnung_raum};
use crate::hausart;
use crate::hausart::standort::stamm;
use crate::interior::wohnung::{self, Adresse, Stil};

/// A house of the same model this close to the old place is the same house, only moved (m).
const NAH: f64 = 25.0;
/// Middle and origin of one house are at most this far apart (m).
const GLEICH: f64 = 7.0;
/// So far (m) a vanished house looks for one of its model: within the quarter a home keeps its
/// floor, its door and all its furniture in another house of the same kind.
const VIERTEL: f64 = 250.0;
/// Extra way a house of another kind counts as farther (m).
const ANDERE_ART: f64 = 300.0;

/// A building of today's map; `zaehlung` as in `einheiten.json` (empty = no apartments
/// known, `[-n]` = one whole house of `n` storeys, else doors per floor).
#[derive(Clone, Debug, PartialEq)]
pub struct Gebaeude {
    pub id: String,
    pub x: f64,
    pub z: f64,
    pub zaehlung: Vec<i64>,
}

impl Gebaeude {
    /// Whether `a` names a unit of this building.
    fn gibt_es(&self, a: &Adresse) -> bool {
        hausart::hat_wohnungen(&self.id) && gibt_es(&self.zaehlung, a)
    }
}

/// One player: life and place (`ort.gebaeude`, "" outdoors).
#[derive(Clone, Debug, PartialEq)]
pub struct Akte {
    pub leben: Leben,
    pub ort: String,
}

/// What happened to one player.
#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Folge {
    /// New house of the home they live in ("" = unchanged).
    pub heim: String,
    /// The house only moved a little.
    pub verschoben: bool,
    /// Bought apartments that got a new address.
    pub gekauft: usize,
    /// Where to put the player: a house id (its door), `strasse` or "" (stays).
    pub ort: String,
    /// Bought apartments that no longer exist and were paid back, and how many pieces of
    /// furniture went into the storage.
    pub abgeloest: usize,
    pub eingelagert: usize,
    /// Money back for what fits neither the new home nor the storage, and for those apartments.
    pub erstattung: i64,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Bericht {
    pub folgen: BTreeMap<String, Folge>,
    pub log: Vec<String>,
}

pub const STRASSE: &str = "strasse";

/// Buildings from JSON `[{"haus", "x", "z", "zaehlung"}]`; broken entries are skipped.
pub fn gebaeude(v: &Value) -> Vec<Gebaeude> {
    let eins = |g: &Value| {
        Some(Gebaeude {
            id: g.get("haus")?.as_str()?.to_string(),
            x: g.get("x")?.as_f64()?,
            z: g.get("z")?.as_f64()?,
            zaehlung: g
                .get("zaehlung")
                .and_then(Value::as_array)
                .into_iter()
                .flatten()
                .filter_map(Value::as_f64)
                .map(|n| n as i64)
                .collect(),
        })
    };
    v.as_array()
        .into_iter()
        .flatten()
        .filter_map(eins)
        .collect()
}

/// [`umziehen`] on the JSON of `HomeNative.relocate`.
pub fn aus_json(v: &Value, jetzt: i64) -> Value {
    let mut spieler: BTreeMap<String, Akte> = v["spieler"]
        .as_object()
        .into_iter()
        .flatten()
        .map(|(id, s)| {
            let akte = Akte {
                leben: super::lesen::lesen(&s["leben"], jetzt),
                ort: s["ort"].as_str().unwrap_or("").to_string(),
            };
            (id.clone(), akte)
        })
        .collect();
    let mut w = super::einrichtung::lesen(&v["wohnungen"]);
    let haeuser = wohnen::haeuser(&v["haeuser"]);
    let b = umziehen(
        &mut spieler,
        &mut w,
        &haeuser,
        &gebaeude(&v["gebaeude"]),
        jetzt,
    );
    let folgen: serde_json::Map<String, Value> = b
        .folgen
        .iter()
        .map(|(id, f)| {
            let mut out = json!(f);
            out["leben"] = json!(spieler[id].leben);
            (id.clone(), out)
        })
        .collect();
    json!({"spieler": folgen, "wohnungen": w, "log": b.log})
}

/// Model and place of a house id.
fn teile(id: &str) -> Option<(&str, f64, f64)> {
    let (modell, at) = id.split_once('@')?;
    let (x, z) = at.split_once(',')?;
    Some((modell, x.parse().ok()?, z.parse().ok()?))
}

fn gruppe(id: &str) -> &str {
    id.split('/').next().unwrap_or("")
}

fn abstand(id: &str, x: f64, z: f64) -> f64 {
    teile(id).map_or(f64::INFINITY, |(_, ax, az)| (ax - x).hypot(az - z))
}

/// Pairs vanished houses with houses of the same model in the quarter, nearest pairs first, so
/// that a house that only moved a little always finds itself; every house is used once, `bewohnt` ones (known before under the same id) not at all.
fn verschobene<'a>(
    weg: &BTreeSet<String>,
    heute: impl Iterator<Item = (&'a str, f64, f64)>,
    bewohnt: &BTreeSet<String>,
) -> BTreeMap<String, String> {
    let mut paare = Vec::new();
    for (id, x, z) in heute.filter(|h| !bewohnt.contains(h.0)) {
        let modell = teile(id).map(|t| stamm(t.0));
        for alt in weg
            .iter()
            .filter(|a| teile(a).map(|t| stamm(t.0)) == modell)
        {
            let d = abstand(alt, x, z);
            if d <= VIERTEL {
                paare.push((d, alt, id));
            }
        }
    }
    paare.sort_by(|a, b| a.0.total_cmp(&b.0).then(a.1.cmp(b.1)).then(a.2.cmp(b.2)));
    let mut out = BTreeMap::new();
    let mut vergeben = BTreeSet::new();
    for (_, alt, neu) in paare {
        if !out.contains_key(alt) && vergeben.insert(neu) {
            out.insert(alt.clone(), neu.to_string());
        }
    }
    out
}

/// Brings all homes of `spieler` to the houses of today; `jetzt`: rent counts up to then.
pub fn umziehen(
    spieler: &mut BTreeMap<String, Akte>,
    w: &mut Wohnungen,
    haeuser: &[Haus],
    gebaeude: &[Gebaeude],
    jetzt: i64,
) -> Bericht {
    let mut b = Bericht::default();
    if !haeuser.is_empty() {
        heime(spieler, w, haeuser, &mut b);
    }
    if !gebaeude.is_empty() {
        gekaufte(spieler, w, gebaeude, jetzt, &mut b);
    }
    orte(spieler, haeuser, gebaeude, &mut b);
    b.folgen.retain(|_, f| *f != Folge::default());
    b
}

/// The homes the players live in (`wohnen.rs`).
fn heime(
    spieler: &mut BTreeMap<String, Akte>,
    w: &mut Wohnungen,
    haeuser: &[Haus],
    b: &mut Bericht,
) {
    let mut belegt: BTreeMap<String, u32> = BTreeMap::new();
    let mut weg: Vec<(i64, String, String)> = Vec::new();
    for (id, a) in spieler.iter() {
        let Some(i) = wohnen::wohnung(&a.leben) else {
            continue;
        };
        let haus = wohnen::haus_von(i).to_string();
        if haeuser.iter().any(|h| h.id == haus) {
            *belegt.entry(haus).or_default() += 1;
        } else {
            weg.push((i.seit, id.clone(), haus));
        }
    }
    // Who lived there first chooses first.
    weg.sort();
    let namen = weg.iter().map(|w| w.2.clone()).collect();
    let bewohnt = belegt.keys().cloned().collect();
    let heute = haeuser.iter().map(|h| (h.id.as_str(), h.x, h.z));
    let nah = verschobene(&namen, heute, &bewohnt);
    for (_, id, alt) in weg {
        let frei = |h: &&Haus| belegt.get(&h.id).copied().unwrap_or(0) < h.plaetze;
        let gleich = nah
            .get(&alt)
            .and_then(|n| haeuser.iter().find(|h| h.id == *n))
            .filter(frei);
        let ziel = gleich.or_else(|| naechstes(&alt, haeuser.iter().filter(frei)));
        let Some(h) = ziel else {
            b.log.push(format!(
                "FEHLER {id}: kein freies Haus für die Wohnung in {alt}, sie bleibt eingetragen"
            ));
            continue;
        };
        *belegt.entry(h.id.clone()).or_default() += 1;
        b.log.push(format!("{id}: Wohnung {alt} -> {}", h.id));
        let leben = &mut spieler.get_mut(&id).expect("known player").leben;
        wohnen::umschreiben(leben, h);
        let f = b.folgen.entry(id.clone()).or_default();
        f.heim = h.id.clone();
        f.verschoben = gleich.is_some_and(|h| abstand(&alt, h.x, h.z) <= NAH);
        f.erstattung += einpassen::neues_modell(w, &id, &h.raum);
    }
}

/// The nearest of `haeuser`; other room models count as farther.
fn naechstes<'a>(alt: &str, haeuser: impl Iterator<Item = &'a Haus>) -> Option<&'a Haus> {
    haeuser
        .map(|h| {
            let art = if gruppe(&h.id) == gruppe(alt) {
                0.0
            } else {
                ANDERE_ART
            };
            (abstand(alt, h.x, h.z) + art, h)
        })
        .min_by(|a, b| a.0.total_cmp(&b.0).then(a.1.id.cmp(&b.1.id)))
        .map(|p| p.1)
}

/// Whether the ids `a` and `b` name one house. The server names a home by the middle of its
/// footprint, the game by the origin of the model.
pub fn gleiches_haus(a: &str, b: &str) -> bool {
    let teile = |id: &str| {
        let (modell, ort) = id.split_once('@')?;
        let (x, z) = ort.split_once(',')?;
        Some((
            modell.to_string(),
            x.parse::<f64>().ok()?,
            z.parse::<f64>().ok()?,
        ))
    };
    match (teile(a), teile(b)) {
        (Some(a), Some(b)) => a.0 == b.0 && (a.1 - b.1).hypot(a.2 - b.2) < GLEICH,
        _ => false,
    }
}

/// Whether `a` names a unit of a building with these door counts.
fn gibt_es(zaehlung: &[i64], a: &Adresse) -> bool {
    match zaehlung {
        [] => true,
        [n @ ..=-1] => a.ganz() && a.nr == -n,
        _ => {
            let n = usize::try_from(a.stock).ok().and_then(|s| zaehlung.get(s));
            !a.ganz() && n.is_some_and(|n| (1..=*n).contains(&a.nr))
        }
    }
}

/// The free unit of `g` most like `alt`: same floor and door, else the nearest one.
fn einheit(g: &Gebaeude, alt: &Adresse, frei: &dyn Fn(&str) -> bool) -> Option<Adresse> {
    let neu = |stock: i64, nr: i64| wohnung::adresse(&format!("{}#{stock}.{nr}", g.id));
    let alle: Vec<Adresse> = match g.zaehlung.as_slice() {
        _ if !hausart::hat_wohnungen(&g.id) => Vec::new(),
        [n @ ..=-1] if alt.ganz() => neu(0, -n).into_iter().collect(),
        [] | [..=-1] => Vec::new(),
        _ if alt.ganz() => Vec::new(),
        z => (1..z.len())
            .flat_map(|s| (1..=z[s]).filter_map(move |nr| neu(s as i64, nr)))
            .collect(),
    };
    alle.into_iter()
        .filter(|a| frei(&a.text()))
        .min_by_key(|a| ((a.stock - alt.stock).abs(), (a.nr - alt.nr).abs()))
}

/// Bought apartments and houses (`eigentum.rs`).
fn gekaufte(
    spieler: &mut BTreeMap<String, Akte>,
    w: &mut Wohnungen,
    gebaeude: &[Gebaeude],
    jetzt: i64,
    b: &mut Bericht,
) {
    let kennung: BTreeMap<&str, &Gebaeude> = gebaeude.iter().map(|g| (g.id.as_str(), g)).collect();
    let mut vergeben: BTreeSet<String> = BTreeSet::new();
    let mut bewohnt = BTreeSet::new();
    let mut offen: Vec<(i64, String, Adresse)> = Vec::new();
    for (id, akte) in spieler.iter() {
        for e in &akte.leben.eigentum {
            let Some(a) = wohnung::adresse(&e.adresse) else {
                continue;
            };
            let haus = kennung.get(a.haus.as_str());
            if haus.is_some() {
                bewohnt.insert(a.haus.clone());
            }
            if haus.is_some_and(|g| g.gibt_es(&a)) {
                vergeben.insert(e.adresse.clone());
            } else {
                offen.push((e.seit, id.clone(), a));
            }
        }
    }
    offen.sort_by(|a, b| (a.0, &a.1, a.2.text()).cmp(&(b.0, &b.1, b.2.text())));
    let weg = offen
        .iter()
        .map(|o| o.2.haus.clone())
        .filter(|h| !kennung.contains_key(h.as_str()))
        .collect();
    let heute = gebaeude.iter().map(|g| (g.id.as_str(), g.x, g.z));
    let nah = verschobene(&weg, heute, &bewohnt);
    for (_, id, alt) in offen {
        // An old furnishing under the same key (sold apartment) must not be overwritten.
        let frei = |t: &str| {
            !vergeben.contains(t) && !w.eintraege.contains_key(&wohnung_raum::schluessel(&id, t))
        };
        let gleich = nah.get(&alt.haus).unwrap_or(&alt.haus);
        let ziel = kennung
            .get(gleich.as_str())
            .and_then(|g| einheit(g, &alt, &frei))
            .or_else(|| naechste_einheit(gebaeude, &alt, &frei));
        let von = alt.text();
        let Some(ziel) = ziel else {
            // The house stands, only this apartment is gone for good.
            let umgebaut = (kennung.get(gleich.as_str()))
                .is_some_and(|g| !g.zaehlung.is_empty() && hausart::hat_wohnungen(&g.id));
            let leben = &mut spieler.get_mut(&id).expect("known player").leben;
            if let Some(a) = umgebaut
                .then(|| abloesung::abloesen(leben, w, &id, &von, jetzt))
                .flatten()
            {
                b.log
                    .push(format!("{id}: Eigentum {von} abgelöst, {} CR", a.geld));
                let f = b.folgen.entry(id).or_default();
                f.abgeloest += 1;
                f.eingelagert += a.moebel;
                f.erstattung += a.geld;
                continue;
            }
            b.log.push(format!(
                "FEHLER {id}: keine freie Wohnung für {von}, sie bleibt eingetragen"
            ));
            continue;
        };
        let neu = ziel.text();
        b.log.push(format!("{id}: Eigentum {von} -> {neu}"));
        vergeben.insert(neu.clone());
        let leben = &mut spieler.get_mut(&id).expect("known player").leben;
        super::eigentum::umschreiben(leben, &von, &neu);
        // The furnishing keeps the old plan until its owner walks in (`einpassen.rs`): only
        // the game knows how big the new apartment is built.
        let nach = wohnung_raum::schluessel(&id, &neu);
        for (n, (ebene, _)) in super::hausraeume::ebenen(&von).iter().enumerate().skip(1) {
            if let Some(s) = w.eintraege.remove(&wohnung_raum::schluessel(&id, ebene)) {
                w.eintraege.insert(format!("{nach}+{n}"), s);
            }
        }
        if let Some(stand) = w.eintraege.remove(&wohnung_raum::schluessel(&id, &von)) {
            w.eintraege.insert(nach, stand);
        }
        b.folgen.entry(id).or_default().gekauft += 1;
    }
}

/// The free unit most like `alt` in the nearest building that has one; an apartment goes to a
/// building of its model in the quarter first, even if others have moved in there.
fn naechste_einheit(
    gebaeude: &[Gebaeude],
    alt: &Adresse,
    frei: &dyn Fn(&str) -> bool,
) -> Option<Adresse> {
    let stil = |id: &str| Stil::von_gruppe(gruppe(id));
    let modell = |id: &str| teile(id).map(|t| t.0.to_string());
    let eigenes = modell(&alt.haus);
    let mut reihe: Vec<(bool, f64, &Gebaeude)> = gebaeude
        .iter()
        .map(|g| {
            let gleich = stil(&g.id) == stil(&alt.haus);
            let art = if gleich { 0.0 } else { ANDERE_ART };
            let d = abstand(&alt.haus, g.x, g.z);
            let anders = alt.ganz() || d > VIERTEL || modell(&g.id) != eigenes;
            (anders, d + art, g)
        })
        .collect();
    reihe.sort_by(|a, b| {
        (a.0.cmp(&b.0))
            .then(a.1.total_cmp(&b.1))
            .then(a.2.id.cmp(&b.2.id))
    });
    reihe.iter().find_map(|(_, _, g)| einheit(g, alt, frei))
}

/// Players inside a home that moved go to its new door, those inside a building that is gone
/// onto the street. Places of a group no building has (ships, tests) are not judged.
fn orte(
    spieler: &BTreeMap<String, Akte>,
    haeuser: &[Haus],
    gebaeude: &[Gebaeude],
    b: &mut Bericht,
) {
    let mut neu = Vec::new();
    for (id, a) in spieler {
        let ort = if let Some(von) = a.ort.strip_prefix("wohnung:") {
            let von = if von.is_empty() { id } else { von };
            let heim = spieler.get(von).and_then(|a| wohnen::wohnung(&a.leben));
            let haus = heim.map_or("", wohnen::haus_von);
            let fehlt = !haus.is_empty() && !haeuser.iter().any(|h| h.id == haus);
            match b.folgen.get(von) {
                Some(f) if !f.heim.is_empty() => f.heim.clone(),
                _ if fehlt && !haeuser.is_empty() => STRASSE.to_string(),
                _ => continue,
            }
        } else if gebaeude.iter().any(|g| gruppe(&g.id) == gruppe(&a.ort))
            && !gebaeude.iter().any(|g| g.id == a.ort)
        {
            STRASSE.to_string()
        } else {
            continue;
        };
        neu.push((id.clone(), ort));
    }
    for (id, ort) in neu {
        b.folgen.entry(id).or_default().ort = ort;
    }
}

#[cfg(test)]
#[path = "umzug_tests.rs"]
mod tests;
