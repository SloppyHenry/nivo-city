//! Templates (blueprints): the furnishing of a home saved under a name (pieces, inner walls,
//! wall, floor and ceiling), applied to another own home, shared with contacts, and ready-made style
//! packages. Applying stores what stands in the target first, then places every piece of the
//! template: from the storage when there, else bought (if wanted and the cash reaches), else
//! listed as missing with its price; pieces that do not fit the target room are listed too.

use std::collections::BTreeMap;

use serde::Serialize;
use serde_json::{Value, json};

use super::einrichtung::{self as e, Stueck, WandSegment, WohnungStand};
use super::einrichtung_flaechen as flaechen;
use super::einrichtung_lager as el;
use super::moebel_angebot as angebot;
use super::moebel_katalog::RaumSpec;
use super::moebel_lager::{self as lager, Lager};

/// Most templates per player.
pub const MAX_VORLAGEN: usize = 12;
/// Discount on a style package bought whole (percent).
pub const PAKET_RABATT: i64 = 10;

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Vorlage {
    pub name: String,
    /// Who made it (`""` = the player themself, else the contact who shared it).
    pub von: String,
    pub wand: String,
    pub boden: String,
    /// `""` = the target keeps its ceiling.
    pub decke: String,
    /// Areas with a surface of their own; those of rooms only fit a home of model `typ`.
    #[serde(skip_serializing_if = "BTreeMap::is_empty")]
    pub flaechen: flaechen::Karte,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub typ: String,
    pub moebel: Vec<Stueck>,
    pub waende: Vec<WandSegment>,
    /// Room sizes the positions belong to (`umbau.rs`).
    pub masse: u64,
}

/// Template of `stand` named `name`.
pub fn aus(stand: &WohnungStand, name: &str, von: &str) -> Result<Vorlage, &'static str> {
    let name = name.trim();
    if name.is_empty() || name.chars().count() > 32 {
        return Err("Name 1 bis 32 Zeichen");
    }
    Ok(Vorlage {
        name: name.to_string(),
        von: von.to_string(),
        wand: stand.wand.clone(),
        boden: stand.boden.clone(),
        decke: stand.decke.clone(),
        flaechen: stand.flaechen.clone(),
        typ: stand.typ.clone(),
        moebel: stand.moebel.clone(),
        waende: stand.waende.clone(),
        masse: stand.masse,
    })
}

/// Adds or replaces `v` (same name) in `liste`.
pub fn ablegen(liste: &mut Vec<Vorlage>, v: Vorlage) -> Result<(), &'static str> {
    if let Some(alt) = liste.iter_mut().find(|x| x.name == v.name) {
        *alt = v;
        return Ok(());
    }
    if liste.len() >= MAX_VORLAGEN {
        return Err("Höchstens 12 Vorlagen");
    }
    liste.push(v);
    Ok(())
}

/// Applies `v` to `stand` with storage `l` and `bar` cash; `kaufen`: buy what the storage
/// lacks. Returns (cost, report `{gesetzt, aus_lager, gekauft, fehlend: [{teil, preis}],
/// passt_nicht: [teil]}`). On `probe` nothing changes, the report tells what would happen.
pub fn anwenden(
    stand: &mut WohnungStand,
    spec: RaumSpec,
    v: &Vorlage,
    bar: i64,
    l: &mut Lager,
    kaufen: bool,
    probe: bool,
) -> Result<(i64, Value), &'static str> {
    let (stand_vorher, lager_vorher) = (stand.clone(), l.clone());
    for uid in stand
        .moebel
        .iter()
        .filter(|m| m.auf.is_empty())
        .map(|m| m.uid.clone())
        .collect::<Vec<_>>()
    {
        el::einlagern(stand, &json!({"uid": uid}), l)?;
    }
    stand.waende.clear();
    stand.buchungen.clear();
    let mut kosten = 0;
    for id in [&v.wand, &v.boden, &v.decke] {
        // A surface the cash does not reach stays as it is.
        if let Ok((k, _)) = flaechen::anwenden(stand, &json!({"oberflaeche": id}), bar - kosten) {
            kosten += k;
        }
    }
    let mut r = Bericht::default();
    let mut neue_wand: BTreeMap<&str, String> = BTreeMap::new();
    for w in &v.waende {
        let a = json!({"x0": w.x0, "z0": w.z0, "x1": w.x1, "z1": w.z1, "wand_art": w.art, "tuer": w.tuer});
        match e::act_wand_bauen(stand, spec, &a, bar - kosten) {
            Ok((k, _)) => {
                kosten += k;
                if let Some(neu) = stand.waende.last() {
                    neue_wand.insert(&w.uid, neu.uid.clone());
                }
            }
            Err(_) => r.passt_nicht.push(format!("wand_{}", w.art)),
        }
    }
    kosten += einzelne(stand, v, &neue_wand, bar - kosten);
    let mut neue_uid: BTreeMap<String, String> = BTreeMap::new();
    let mut reihe: Vec<&Stueck> = v.moebel.iter().filter(|m| m.auf.is_empty()).collect();
    reihe.extend(v.moebel.iter().filter(|m| !m.auf.is_empty()));
    for m in reihe {
        kosten += setzen(
            stand,
            spec,
            m,
            &mut neue_uid,
            bar - kosten,
            l,
            kaufen,
            &mut r,
        );
    }
    let bericht = r.json(kosten);
    if probe {
        *stand = stand_vorher;
        *l = lager_vorher;
        return Ok((0, bericht));
    }
    Ok((kosten, bericht))
}

/// The surfaces of single areas; rooms only match in the same home model.
fn einzelne(
    stand: &mut WohnungStand,
    v: &Vorlage,
    neue_wand: &BTreeMap<&str, String>,
    bar: i64,
) -> i64 {
    let mut kosten = 0;
    for (key, id) in &v.flaechen {
        let ort = key.split(':').nth(1).unwrap_or("");
        let ziel = match neue_wand.get(ort) {
            Some(neu) => key.replacen(ort, neu, 1),
            None if ort.starts_with('r') && v.typ == stand.typ => key.clone(),
            None => continue,
        };
        let a = json!({"oberflaeche": id, "ziel": ziel});
        if let Ok((k, _)) = flaechen::anwenden(stand, &a, bar - kosten) {
            kosten += k;
        }
    }
    kosten
}

#[derive(Default)]
struct Bericht {
    gesetzt: i64,
    aus_lager: i64,
    gekauft: i64,
    fehlend: Vec<Value>,
    passt_nicht: Vec<String>,
}

impl Bericht {
    fn json(&self, kosten: i64) -> Value {
        json!({
            "gesetzt": self.gesetzt, "aus_lager": self.aus_lager, "gekauft": self.gekauft,
            "kosten": kosten, "fehlend": self.fehlend, "passt_nicht": self.passt_nicht,
            "fehlend_preis": self.fehlend.iter().map(|f| f["preis"].as_i64().unwrap_or(0)).sum::<i64>(),
        })
    }
}

#[allow(clippy::too_many_arguments)]
fn setzen(
    stand: &mut WohnungStand,
    spec: RaumSpec,
    m: &Stueck,
    neue_uid: &mut BTreeMap<String, String>,
    bar: i64,
    l: &mut Lager,
    kaufen: bool,
    r: &mut Bericht,
) -> i64 {
    let auf = if m.auf.is_empty() {
        String::new()
    } else {
        match neue_uid.get(&m.auf) {
            Some(u) => u.clone(),
            None => {
                r.passt_nicht.push(m.teil.clone());
                return 0;
            }
        }
    };
    let raum = &stand.typ;
    if e::in_wand(&super::wohnung_raum::hindernisse(raum), m)
        || super::einrichtung_fenster::verdeckt(&super::wohnung_raum::fenster(raum), m)
    {
        r.passt_nicht.push(m.teil.clone());
        return 0;
    }
    let im_lager = lager::bestand(l, &m.teil) > 0;
    let preis = angebot::angebot(&m.teil).map_or(0, |a| a.preis);
    if !im_lager && (!kaufen || preis <= 0 || preis > bar) {
        r.fehlend.push(json!({"teil": m.teil, "preis": preis}));
        return 0;
    }
    let a = json!({
        "teil": m.teil, "x": m.x, "y": m.y, "z": m.z, "rot": m.rot, "farbe": m.farbe,
        "wand": m.wand, "auf": auf, "motiv": m.motiv,
    });
    let mut aus_lager = false;
    let a = super::einrichtung_ort::an_seine_wand(spec, a);
    match el::setzen(stand, spec, &a, bar, l, &mut aus_lager) {
        Ok((k, _)) => {
            if let Some(neu) = stand.moebel.last() {
                neue_uid.insert(m.uid.clone(), neu.uid.clone());
            }
            r.gesetzt += 1;
            if aus_lager {
                r.aus_lager += 1;
            } else {
                r.gekauft += 1;
            }
            k
        }
        Err(_) => {
            r.passt_nicht.push(m.teil.clone());
            0
        }
    }
}

/// Stored templates of all players, sanitized.
pub fn lesen(v: Option<&Value>) -> BTreeMap<String, Vec<Vorlage>> {
    let mut out = BTreeMap::new();
    for (spieler, liste) in v.and_then(Value::as_object).into_iter().flatten() {
        let vs: Vec<Vorlage> = liste
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(lesen_eine)
            .take(MAX_VORLAGEN)
            .collect();
        if !spieler.is_empty() && spieler.len() <= 40 && !vs.is_empty() {
            out.insert(spieler.clone(), vs);
        }
    }
    out
}

pub(super) fn lesen_eine(v: &Value) -> Option<Vorlage> {
    let text = |k: &str| v.get(k).and_then(Value::as_str).unwrap_or("").to_string();
    let name = text("name");
    if name.is_empty() || name.chars().count() > 32 {
        return None;
    }
    let liste = |k: &str| {
        v.get(k)
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default()
    };
    Some(Vorlage {
        name,
        von: text("von").chars().take(40).collect(),
        wand: text("wand"),
        boden: text("boden"),
        decke: text("decke"),
        flaechen: flaechen::lesen(v.get("flaechen")),
        typ: text("typ"),
        moebel: liste("moebel")
            .iter()
            .filter_map(e::lesen_stueck)
            .take(e::MAX_MOEBEL)
            .collect(),
        waende: liste("waende")
            .iter()
            .filter_map(e::lesen_wand)
            .take(e::MAX_WAENDE)
            .collect(),
        masse: v.get("masse").and_then(Value::as_u64).unwrap_or(1),
    })
}

#[cfg(test)]
#[path = "einrichtung_vorlage_tests.rs"]
mod tests;
