//! Server-authoritative apartment furnishing: layout, placement validation, economy and sync.
//!
//! Pure logic without Godot types (`cargo test`). Every player's apartment is stored under
//! `wohnungen[owner_id]` in the world state so every visitor sees the exact same room.

use std::collections::BTreeMap;

use serde::Serialize;
use serde_json::Value;

use super::einrichtung_auf as auf;
use super::einrichtung_buchung::{self as buchung, Buchung};
use super::einrichtung_decke as decke;
use super::einrichtung_flaechen as flaechen;
use super::einrichtung_lager as el;
use super::einrichtung_motiv as motiv;
use super::moebel_katalog::{self as kat, BODEN_Y, FARBEN, MoebelDef, RaumSpec, VERKAUF_PROZENT};
use super::moebel_lager::{self as lager, Lager};
use super::wohnung_raum::Sperren;

pub const MAX_MOEBEL: usize = 80;
pub const MAX_WAENDE: usize = 40;
pub const MAX_ABRISS: usize = 24;
pub const WAND_PREIS_PRO_M: i64 = 25;
pub const HALB_WAND_PREIS_PRO_M: i64 = 15;
pub const TUER_WAND_PREIS_PRO_M: i64 = 45;
pub const ABRISS_PREIS: i64 = 10;
const TUER_FREI_HALB: f64 = 0.75;
const TUER_FREI_TIEFE: f64 = 1.3;
const EPS: f64 = 0.04;
const WAENDE_DES_HAUSES: &str = "Die Wände gehören hier zum Haus";

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct WandSegment {
    pub uid: String,
    pub x0: f64,
    pub z0: f64,
    pub x1: f64,
    pub z1: f64,
    /// `"voll"`, `"halb"` or `"tuer"`.
    pub art: String,
    /// Door model id when `art == "tuer"`, otherwise `""`.
    pub tuer: String,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct AbrissBox {
    pub uid: String,
    pub x0: f64,
    pub z0: f64,
    pub x1: f64,
    pub z1: f64,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Stueck {
    pub uid: String,
    pub teil: String,
    pub x: f64,
    pub y: f64,
    pub z: f64,
    pub rot: i64,
    pub farbe: String,
    /// `""` for floor/carpet items, `"-x" | "+x" | "-z" | "+z"` for wall items.
    pub wand: String,
    /// Uid of the carrier this piece stands on (`""` = floor or wall).
    pub auf: String,
    /// Picture of a frame piece (`einrichtung_motiv.rs`), else `""`.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub motiv: String,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct WohnungStand {
    pub typ: String,
    /// Room sizes the positions belong to (`umbau.rs`).
    pub masse: u64,
    pub wand: String,
    pub boden: String,
    pub decke: String,
    /// Areas with a surface of their own (`einrichtung_flaechen.rs`).
    #[serde(skip_serializing_if = "BTreeMap::is_empty")]
    pub flaechen: flaechen::Karte,
    pub rev: u64,
    pub naechste_id: u64,
    pub moebel: Vec<Stueck>,
    pub waende: Vec<WandSegment>,
    pub abriss: Vec<AbrissBox>,
    /// Last deals, newest last (see `einrichtung_buchung`).
    pub buchungen: Vec<Buchung>,
    /// Uids of lamps, TVs and radios switched on (`einrichtung_nutzung`).
    pub an: Vec<String>,
    /// Piece uid → controls moved away from how the model stands (`einrichtung_teile.rs`).
    #[serde(skip_serializing_if = "BTreeMap::is_empty")]
    pub teile: BTreeMap<String, Vec<String>>,
    /// Numbers of the rooms whose light is switched off (`einrichtung_teile.rs`).
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub dunkel: Vec<usize>,
    /// Seat or bed uid → player sitting or lying there (cleared when the server starts).
    pub belegt: BTreeMap<String, String>,
    /// `player|uid` → game second from which the fridge has a snack again.
    pub pausen: BTreeMap<String, i64>,
    /// Station the radios of the room play (`""` = `START_SENDER` of the use rules).
    pub sender: String,
    /// Visitor → stars 1–5 (`einrichtung_besuch.rs`).
    pub bewertungen: BTreeMap<String, i64>,
    /// Who may visit: `nur_ich`, `kontakte` (`""`) or `alle`.
    pub besuch: String,
    /// Visitor → Unix second until which they may come in (opened door, invitation).
    pub einlass: BTreeMap<String, i64>,
    /// Visitor → Unix second until which their ring waits.
    pub klingeln: BTreeMap<String, i64>,
    /// Lamp uid → colour and brightness (`einrichtung_licht.rs`).
    pub licht: BTreeMap<String, super::einrichtung_licht::Licht>,
    /// Neon sign uid → own text and colour.
    pub schilder: BTreeMap<String, super::einrichtung_licht::Schild>,
    /// Saved light scenes and the last one switched.
    pub szenen: BTreeMap<String, super::einrichtung_licht::Szene>,
    pub szene: String,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Wohnungen {
    pub eintraege: BTreeMap<String, WohnungStand>,
    /// Furniture storage per player (`moebel_lager.rs`); belongs to the player, not a home.
    pub lager: BTreeMap<String, Lager>,
    /// Furnishing goals each player has reached (`einrichtung_ziele.rs`).
    pub ziele: BTreeMap<String, Vec<String>>,
    /// Saved templates per player (`einrichtung_vorlage.rs`).
    pub vorlagen: BTreeMap<String, Vec<super::einrichtung_vorlage::Vorlage>>,
    /// Daily offer pieces each player bought today (`einrichtung_sammeln.rs`).
    pub tageskauf: BTreeMap<String, super::einrichtung_sammeln::Tageskauf>,
    /// `player|house` → what the new rooms of a house sent into the storage, until the owner
    /// walks in (`hausraeume.rs`).
    #[serde(skip_serializing_if = "BTreeMap::is_empty")]
    pub umstellung: BTreeMap<String, super::hausraeume::Umstellung>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Ergebnis {
    pub stand: WohnungStand,
    pub kosten: i64,
    pub erstattung: i64,
    /// The acting player's storage afterwards.
    pub lager: Lager,
    /// Goals reached by this action `[{id, name, belohnung}]` (the server pays them).
    pub ziele: Vec<Value>,
    /// Report of applying a template (`einrichtung_vorlage::anwenden`), else null.
    pub bericht: Value,
}

/// Starter "ranzige Spilunke" layout for apartment model `typ`.
pub fn standard_stand(typ: &str) -> WohnungStand {
    if super::wohnung_raum::ist_wohnung(typ) {
        return leerer_stand(typ);
    }
    let spec = kat::raum(typ);
    let mut moebel = Vec::new();
    for (idx, (teil, x, y, z, rot, wand)) in kat::start_spilunke(spec.typ).into_iter().enumerate() {
        moebel.push(Stueck {
            uid: format!("m{}", idx + 1),
            teil: teil.to_string(),
            x: round2(x),
            y: round2(y),
            z: round2(z),
            rot: rot.rem_euclid(4),
            farbe: "standard".to_string(),
            wand: wand.to_string(),
            auf: String::new(),
            motiv: String::new(),
        });
    }
    motiv::fuellen(&mut moebel);
    let mut next = moebel.len() as u64 + 1;
    let mut waende = Vec::new();
    for (x0, z0, x1, z1, art, tuer) in kat::start_waende(spec.typ) {
        waende.push(WandSegment {
            uid: format!("w{next}"),
            x0: round2(x0),
            z0: round2(z0),
            x1: round2(x1),
            z1: round2(z1),
            art: art.to_string(),
            tuer: tuer.to_string(),
        });
        next += 1;
    }
    WohnungStand {
        typ: spec.typ.to_string(),
        masse: super::umbau::STAND_MASSE,
        wand: "wand_spilunke".to_string(),
        boden: "boden_spilunke".to_string(),
        decke: flaechen::DECKE.to_string(),
        flaechen: BTreeMap::new(),
        rev: 1,
        naechste_id: next,
        moebel,
        waende,
        abriss: Vec::new(),
        buchungen: Vec::new(),
        an: Vec::new(),
        teile: BTreeMap::new(),
        dunkel: Vec::new(),
        belegt: BTreeMap::new(),
        pausen: BTreeMap::new(),
        sender: String::new(),
        bewertungen: BTreeMap::new(),
        besuch: super::einrichtung_besuch::KONTAKTE.to_string(),
        einlass: BTreeMap::new(),
        klingeln: BTreeMap::new(),
        licht: BTreeMap::new(),
        schilder: BTreeMap::new(),
        szenen: BTreeMap::new(),
        szene: String::new(),
    }
}

/// A bought apartment starts empty (no Spilunke): plain walls and floor.
fn leerer_stand(typ: &str) -> WohnungStand {
    WohnungStand {
        typ: typ.to_string(),
        masse: super::umbau::masse_fuer(typ),
        wand: "wand_spilunke".to_string(),
        boden: "boden_spilunke".to_string(),
        decke: flaechen::DECKE.to_string(),
        flaechen: BTreeMap::new(),
        rev: 1,
        naechste_id: 1,
        moebel: Vec::new(),
        waende: Vec::new(),
        abriss: Vec::new(),
        buchungen: Vec::new(),
        an: Vec::new(),
        teile: BTreeMap::new(),
        dunkel: Vec::new(),
        belegt: BTreeMap::new(),
        pausen: BTreeMap::new(),
        sender: String::new(),
        bewertungen: BTreeMap::new(),
        besuch: super::einrichtung_besuch::KONTAKTE.to_string(),
        einlass: BTreeMap::new(),
        klingeln: BTreeMap::new(),
        licht: BTreeMap::new(),
        schilder: BTreeMap::new(),
        szenen: BTreeMap::new(),
        szene: String::new(),
    }
}

/// Sanitizes stored `wohnungen` JSON; broken entries are skipped, furnishings stored for
/// the smaller rooms of before are converted (`umbau.rs`).
pub fn lesen(raw: &Value) -> Wohnungen {
    let mut out = Wohnungen {
        vorlagen: super::einrichtung_vorlage::lesen(raw.get("vorlagen")),
        tageskauf: super::einrichtung_sammeln::lesen(raw.get("tageskauf")),
        umstellung: lesen_umstellung(raw.get("umstellung")),
        ..Wohnungen::default()
    };
    for (owner, val) in raw
        .get("lager")
        .and_then(Value::as_object)
        .into_iter()
        .flatten()
    {
        let l = lager::lesen(Some(val));
        if !owner.is_empty() && owner.len() <= 40 && !l.is_empty() {
            out.lager.insert(owner.clone(), l);
        }
    }
    for (spieler, val) in raw
        .get("ziele")
        .and_then(Value::as_object)
        .into_iter()
        .flatten()
    {
        let ids: Vec<String> = val
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
            .filter(|id| super::einrichtung_ziele::ZIELE.iter().any(|z| z.0 == *id))
            .map(str::to_string)
            .collect();
        if !spieler.is_empty() && spieler.len() <= 40 && !ids.is_empty() {
            out.ziele.insert(spieler.clone(), ids);
        }
    }
    let eintraege = raw.get("eintraege").and_then(Value::as_object);
    for (owner, val) in eintraege.into_iter().flatten() {
        if owner.is_empty() || owner.len() > 200 {
            continue;
        }
        if let Some(stand) = lesen_stand(val) {
            out.eintraege.insert(owner.clone(), stand);
        }
    }
    super::hausraeume::umstellen(&mut out);
    super::umbau::umrechnen(&mut out);
    super::einrichtung_richtung::richten(&mut out);
    super::einrichtung_decke::aufhaengen(&mut out);
    out
}

fn lesen_umstellung(v: Option<&Value>) -> BTreeMap<String, super::hausraeume::Umstellung> {
    let eins = |u: &Value| super::hausraeume::Umstellung {
        moebel: as_u64(u.get("moebel")).unwrap_or(0) as usize,
        geld: as_i64(u.get("geld")).unwrap_or(0).max(0),
    };
    v.and_then(Value::as_object)
        .into_iter()
        .flatten()
        .filter(|(k, _)| k.len() <= 200)
        .map(|(k, u)| (k.clone(), eins(u)))
        .collect()
}

fn lesen_stand(v: &Value) -> Option<WohnungStand> {
    let obj = v.as_object()?;
    let stimmung = super::einrichtung_licht::lesen(v);
    let raw_typ = obj.get("typ").and_then(Value::as_str).unwrap_or("");
    let typ = if super::wohnung_raum::ist_wohnung(raw_typ) {
        raw_typ
    } else {
        kat::raum(raw_typ).typ
    };
    let wand = clean_surface(
        obj.get("wand").and_then(Value::as_str),
        "wand",
        "wand_spilunke",
    );
    let boden = clean_surface(
        obj.get("boden").and_then(Value::as_str),
        "boden",
        "boden_spilunke",
    );
    let rev = as_u64(obj.get("rev")).unwrap_or(1).max(1);
    let mut moebel = Vec::new();
    let mut max_id = 0u64;
    if let Some(arr) = obj.get("moebel").and_then(Value::as_array) {
        for item in arr.iter().take(MAX_MOEBEL) {
            if let Some(st) = lesen_stueck(item) {
                if let Some(n) = st.uid.strip_prefix('m').and_then(|s| s.parse::<u64>().ok()) {
                    max_id = max_id.max(n);
                }
                moebel.push(st);
            }
        }
    }
    motiv::fuellen(&mut moebel);
    let mut waende = Vec::new();
    if let Some(arr) = obj.get("waende").and_then(Value::as_array) {
        for item in arr.iter().take(MAX_WAENDE) {
            if let Some(ws) = lesen_wand(item) {
                if let Some(n) = ws.uid.strip_prefix('w').and_then(|s| s.parse::<u64>().ok()) {
                    max_id = max_id.max(n);
                }
                waende.push(ws);
            }
        }
    }
    let mut abriss = Vec::new();
    if let Some(arr) = obj.get("abriss").and_then(Value::as_array) {
        for item in arr.iter().take(MAX_ABRISS) {
            if let Some(ab) = lesen_abriss(item) {
                if let Some(n) = ab.uid.strip_prefix('a').and_then(|s| s.parse::<u64>().ok()) {
                    max_id = max_id.max(n);
                }
                abriss.push(ab);
            }
        }
    }
    let next = as_u64(obj.get("naechste_id")).unwrap_or(max_id + 1);
    Some(WohnungStand {
        typ: typ.to_string(),
        masse: as_u64(obj.get("masse")).unwrap_or(1),
        wand,
        boden,
        decke: clean_surface(
            obj.get("decke").and_then(Value::as_str),
            "decke",
            flaechen::DECKE,
        ),
        flaechen: flaechen::lesen(obj.get("flaechen")),
        rev,
        naechste_id: next.max(max_id + 1),
        moebel,
        waende,
        abriss,
        buchungen: buchung::lesen(obj.get("buchungen")),
        an: super::einrichtung_nutzung::lesen_an(obj.get("an")),
        teile: super::einrichtung_teile::lesen(obj.get("teile")),
        dunkel: super::einrichtung_teile::lesen_dunkel(obj.get("dunkel")),
        belegt: lesen_karte(obj.get("belegt"), |v| v.as_str().map(str::to_string)),
        pausen: lesen_karte(obj.get("pausen"), |v| as_i64(Some(v))),
        sender: super::einrichtung_nutzung::sender_id(obj.get("sender").and_then(Value::as_str))
            .unwrap_or_default(),
        bewertungen: lesen_karte(obj.get("bewertungen"), |v| {
            as_i64(Some(v)).filter(|n| (1..=5).contains(n))
        }),
        besuch: super::einrichtung_besuch::recht(
            obj.get("besuch").and_then(Value::as_str).unwrap_or(""),
        )
        .to_string(),
        einlass: lesen_karte(obj.get("einlass"), |v| as_i64(Some(v))),
        klingeln: lesen_karte(obj.get("klingeln"), |v| as_i64(Some(v))),
        licht: stimmung.0,
        schilder: stimmung.1,
        szenen: stimmung.2,
        szene: obj
            .get("szene")
            .and_then(Value::as_str)
            .unwrap_or("")
            .chars()
            .take(16)
            .collect(),
    })
}

/// Small string-keyed map of the use state; broken entries are skipped.
fn lesen_karte<T>(v: Option<&Value>, f: impl Fn(&Value) -> Option<T>) -> BTreeMap<String, T> {
    v.and_then(Value::as_object)
        .into_iter()
        .flatten()
        .filter(|(k, _)| !k.is_empty() && k.len() <= 64)
        .filter_map(|(k, v)| f(v).map(|t| (k.clone(), t)))
        .take(64)
        .collect()
}

pub(super) fn lesen_wand(v: &Value) -> Option<WandSegment> {
    let uid = v.get("uid")?.as_str()?.trim();
    if uid.is_empty() || uid.len() > 24 {
        return None;
    }
    let (x0, z0) = (v.get("x0")?.as_f64()?, v.get("z0")?.as_f64()?);
    let (x1, z1) = (v.get("x1")?.as_f64()?, v.get("z1")?.as_f64()?);
    if !x0.is_finite() || !z0.is_finite() || !x1.is_finite() || !z1.is_finite() {
        return None;
    }
    let art = clean_wand_art(v.get("art").and_then(Value::as_str));
    let tuer = clean_tuer(v.get("tuer").and_then(Value::as_str), &art);
    Some(WandSegment {
        uid: uid.to_string(),
        x0: round2(x0),
        z0: round2(z0),
        x1: round2(x1),
        z1: round2(z1),
        art,
        tuer,
    })
}

fn lesen_abriss(v: &Value) -> Option<AbrissBox> {
    let uid = v.get("uid")?.as_str()?.trim();
    if uid.is_empty() || uid.len() > 24 {
        return None;
    }
    let (x0, z0) = (v.get("x0")?.as_f64()?, v.get("z0")?.as_f64()?);
    let (x1, z1) = (v.get("x1")?.as_f64()?, v.get("z1")?.as_f64()?);
    if !x0.is_finite() || !z0.is_finite() || !x1.is_finite() || !z1.is_finite() {
        return None;
    }
    Some(AbrissBox {
        uid: uid.to_string(),
        x0: round2(x0.min(x1)),
        z0: round2(z0.min(z1)),
        x1: round2(x0.max(x1)),
        z1: round2(z0.max(z1)),
    })
}

pub(super) fn lesen_stueck(v: &Value) -> Option<Stueck> {
    let uid = v.get("uid")?.as_str()?.trim();
    let teil = v.get("teil")?.as_str()?.trim();
    if uid.is_empty() || uid.len() > 24 || kat::moebel_by_id(teil).is_none() {
        return None;
    }
    let x = v.get("x")?.as_f64()?;
    let y = v.get("y")?.as_f64()?;
    let z = v.get("z")?.as_f64()?;
    if !x.is_finite() || !y.is_finite() || !z.is_finite() {
        return None;
    }
    let rot = as_i64(v.get("rot")).unwrap_or(0).rem_euclid(4);
    let farbe = clean_farbe(v.get("farbe").and_then(Value::as_str));
    let wand = clean_wand(v.get("wand").and_then(Value::as_str));
    Some(Stueck {
        uid: uid.to_string(),
        teil: teil.to_string(),
        x: round2(x),
        y: round2(y),
        z: round2(z),
        rot,
        farbe,
        wand,
        auf: clean_uid(v.get("auf").and_then(Value::as_str)),
        motiv: motiv::lesen(teil, v.get("motiv")),
    })
}

/// Ensures `besitzer` has a furnished apartment (creates the starter Spilunke if missing).
pub fn sicherstellen<'a>(w: &'a mut Wohnungen, besitzer: &str, typ: &str) -> &'a mut WohnungStand {
    let st = w
        .eintraege
        .entry(besitzer.to_string())
        .or_insert_with(|| standard_stand(typ));
    // A bought apartment first opened on the phone learns the game's size later.
    if super::wohnung_raum::ohne_masse(&st.typ, typ) {
        st.typ = typ.to_string();
    }
    st
}

/// Applies an editor action (`setzen`, `bewegen`, `entfernen`, `oberflaeche`) to `besitzer`'s home.
pub fn anwenden(
    w: &mut Wohnungen,
    besitzer: &str,
    typ: &str,
    aktion: &Value,
    bar: i64,
) -> Result<Ergebnis, &'static str> {
    // `besitzer` is a home key (`wohnung_raum::schluessel`); the storage is the player's.
    let spieler = super::wohnung_raum::spieler_von(besitzer).to_string();
    let art = aktion.get("art").and_then(Value::as_str).unwrap_or("");
    if let Some(r) =
        super::einrichtung_vorlagen_akt::verwalten(w, &spieler, besitzer, typ, art, aktion)
    {
        return r;
    }
    let aktion = &super::einrichtung_vorlagen_akt::mit_vorlage(w, &spieler, art, aktion)?;
    if art == "tageskauf" {
        super::einrichtung_sammeln::vorpruefen(w, &spieler, aktion)?;
    }
    let mut l = w.lager.remove(&spieler).unwrap_or_default();
    let vorher = l.clone();
    let mut bericht = Value::Null;
    let res = anwenden_mit(w, besitzer, typ, aktion, bar, &mut l, &mut bericht);
    let ziele = match &res {
        Ok((stand, _, _)) => {
            let mut schon = w.ziele.remove(&spieler).unwrap_or_default();
            let neu = super::einrichtung_ziele::neue(stand, &mut schon);
            for z in &neu {
                if let Some(t) = z.get("stueck").and_then(Value::as_str) {
                    // A reward is never lost, even if the storage is full.
                    lager::einlagern_vom_umzug(&mut l, t, "standard", 1);
                }
            }
            if !schon.is_empty() {
                w.ziele.insert(spieler.clone(), schon);
            }
            if art == "tageskauf" {
                super::einrichtung_sammeln::merken(w, &spieler, aktion);
            }
            neu
        }
        Err(_) => Vec::new(),
    };
    let l = if res.is_ok() { l } else { vorher };
    if !l.is_empty() {
        w.lager.insert(spieler.clone(), l.clone());
    }
    res.map(|(stand, kosten, erstattung)| Ergebnis {
        stand,
        kosten,
        erstattung,
        lager: l,
        ziele,
        bericht,
    })
}

fn anwenden_mit(
    w: &mut Wohnungen,
    besitzer: &str,
    typ: &str,
    aktion: &Value,
    bar: i64,
    l: &mut Lager,
    bericht: &mut Value,
) -> Result<(WohnungStand, i64, i64), &'static str> {
    let stand = sicherstellen(w, besitzer, typ);
    // The phone sends plain floor points; wall and on-top spots come from the rules.
    let aktion = &super::einrichtung_ort::ausfuellen(stand, aktion);
    let art = aktion.get("art").and_then(Value::as_str).unwrap_or("");
    if art == "sitzung_ende" {
        // The editor closed: taking back at the same money only lasts one session.
        stand.buchungen.clear();
        return Ok((stand.clone(), 0, 0));
    }
    if let Some(r) = el::nur_lager(art, aktion, bar, l) {
        // Storage only: the apartment and its revision stay as they are.
        let (kosten, erstattung) = r?;
        return Ok((stand.clone(), kosten, erstattung));
    }
    let spec = kat::raum(&stand.typ);
    let vorher = stand.clone();
    let mut aus_lager = false;
    let (kosten, erstattung) = match art {
        "setzen" => el::setzen(stand, spec, aktion, bar, l, &mut aus_lager)?,
        "bewegen" => act_bewegen(stand, spec, aktion)?,
        "entfernen" => act_entfernen(stand, aktion)?,
        "einlagern" => el::einlagern(stand, aktion, l)?,
        "oberflaeche" => flaechen::anwenden(stand, aktion, bar)?,
        "wand_bauen" => act_wand_bauen(stand, spec, aktion, bar)?,
        "wand_entfernen" => act_wand_entfernen(stand, aktion)?,
        "wand_abreissen" => act_wand_abreissen(stand, spec, aktion, bar)?,
        "zuruecknehmen" => buchung::zuruecknehmen(stand, spec, aktion, bar, l)?,
        "licht" => super::einrichtung_licht::licht_setzen(stand, aktion).map(|()| (0, 0))?,
        "motiv" => motiv::setzen(stand, aktion).map(|()| (0, 0))?,
        "schild" => super::einrichtung_licht::schild_setzen(stand, aktion).map(|()| (0, 0))?,
        "szene" => {
            let name = aktion.get("name").and_then(Value::as_str).unwrap_or("");
            super::einrichtung_licht::szene(stand, &name.trim().to_lowercase()).map(|()| (0, 0))?
        }
        "szene_speichern" => {
            super::einrichtung_licht::szene_speichern(stand, aktion).map(|()| (0, 0))?
        }
        "vorlage_anwenden" => {
            let (k, b) = super::einrichtung_vorlagen_akt::anwenden(stand, spec, aktion, bar, l)?;
            *bericht = b;
            (k, 0)
        }
        "tageskauf" => (super::einrichtung_sammeln::kaufen(l, aktion, bar)?, 0),
        "paket_kaufen" => {
            let id = aktion.get("paket").and_then(Value::as_str).unwrap_or("");
            (super::einrichtung_pakete::kaufen(l, id, bar)?, 0)
        }
        _ => return Err("Unbekannte Einrichtungs-Aktion"),
    };
    if let Some(e) = hindernis(stand, &vorher, art) {
        *stand = vorher;
        return Err(e);
    }
    flaechen::aufraeumen(stand);
    motiv::fuellen(&mut stand.moebel);
    buchung::merken(
        (art, aktion),
        &vorher,
        stand,
        (kosten, erstattung),
        aus_lager,
    );
    super::einrichtung_nutzung::aufraeumen(stand);
    super::einrichtung_teile::aufraeumen(stand);
    super::einrichtung_licht::aufraeumen(stand);
    stand.rev += 1;
    Ok((stand.clone(), kosten, erstattung))
}

/// Pieces must stay clear of inner walls, built-in units and windows. Taking back a sale puts a
/// piece where it was, wall or not.
fn hindernis(stand: &WohnungStand, vorher: &WohnungStand, art: &str) -> Option<&'static str> {
    if art != "zuruecknehmen" && super::wohnung_waende::neu_in_wand(vorher, stand) {
        return Some("Dort steht eine Wand");
    }
    super::einrichtung_fenster::neu_verdeckt(vorher, stand).then_some("Dort ist ein Fenster")
}

/// Whether `m` (on the floor or at the ceiling) overlaps something of the room itself.
pub(super) fn in_wand(sperren: &Sperren, m: &Stueck) -> bool {
    let Some(def) = kat::moebel_by_id(&m.teil) else {
        return false;
    };
    let rects = match def.montage.as_str() {
        "boden" if m.auf.is_empty() => &sperren.boden,
        decke::DECKE => &sperren.decke,
        _ => return false,
    };
    let (hx, hz) = half_size(def, m.rot);
    rects.iter().any(|r| {
        m.x + hx > r[0] + EPS
            && m.x - hx < r[2] - EPS
            && m.z + hz > r[1] + EPS
            && m.z - hz < r[3] - EPS
    })
}

pub(super) fn act_setzen(
    stand: &mut WohnungStand,
    spec: RaumSpec,
    a: &Value,
    bar: i64,
) -> Result<(i64, i64), &'static str> {
    if stand.moebel.len() >= MAX_MOEBEL {
        return Err("Die Wohnung ist voll");
    }
    let teil = a.get("teil").and_then(Value::as_str).unwrap_or("");
    let def = kat::moebel_by_id(teil).ok_or("Unbekanntes Möbelstück")?;
    if bar < def.preis {
        return Err("Dafür reicht dein Bargeld nicht");
    }
    let mut st = build_stueck(format!("m{}", stand.naechste_id), def, a)?;
    auf::hoehe(&mut st, &stand.moebel);
    decke::hoehe(&mut st, def, spec);
    pruefen(&st, def, spec, &stand.moebel, None)?;
    stand.naechste_id += 1;
    stand.moebel.push(st);
    Ok((def.preis, 0))
}

fn act_bewegen(
    stand: &mut WohnungStand,
    spec: RaumSpec,
    a: &Value,
) -> Result<(i64, i64), &'static str> {
    let uid = a.get("uid").and_then(Value::as_str).unwrap_or("");
    let idx = stand
        .moebel
        .iter()
        .position(|m| m.uid == uid)
        .ok_or("Möbelstück nicht gefunden")?;
    let def = kat::moebel_by_id(&stand.moebel[idx].teil).ok_or("Unbekanntes Möbelstück")?;
    let mut neu = build_stueck(uid.to_string(), def, a)?;
    if neu.auf == uid {
        return Err("Das kann nicht auf sich selbst stehen");
    }
    neu.motiv.clone_from(&stand.moebel[idx].motiv);
    auf::hoehe(&mut neu, &stand.moebel);
    decke::hoehe(&mut neu, def, spec);
    pruefen(&neu, def, spec, &stand.moebel, Some(uid))?;
    let alt = std::mem::replace(&mut stand.moebel[idx], neu.clone());
    auf::mitnehmen(&mut stand.moebel, &alt, &neu);
    Ok((0, 0))
}

fn act_entfernen(stand: &mut WohnungStand, a: &Value) -> Result<(i64, i64), &'static str> {
    let uid = a.get("uid").and_then(Value::as_str).unwrap_or("");
    if !stand.moebel.iter().any(|m| m.uid == uid) {
        return Err("Möbelstück nicht gefunden");
    }
    let riders = auf::reiter(&stand.moebel, uid);
    let mut refund = 0;
    stand.moebel.retain(|m| {
        let weg = m.uid == uid || riders.contains(&m.uid);
        if weg {
            refund += kat::moebel_by_id(&m.teil)
                .map(|d| (d.preis * VERKAUF_PROZENT) / 100)
                .unwrap_or(0);
        }
        !weg
    });
    Ok((0, refund))
}

pub(super) fn act_wand_bauen(
    stand: &mut WohnungStand,
    spec: RaumSpec,
    a: &Value,
    bar: i64,
) -> Result<(i64, i64), &'static str> {
    if super::hausraeume::ist(&stand.typ) {
        return Err(WAENDE_DES_HAUSES);
    }
    if stand.waende.len() >= MAX_WAENDE {
        return Err("Zu viele Innenwände");
    }
    let (x0, z0) = (
        a.get("x0").and_then(Value::as_f64).ok_or("Start fehlt")?,
        a.get("z0").and_then(Value::as_f64).ok_or("Start fehlt")?,
    );
    let (x1, z1) = (
        a.get("x1").and_then(Value::as_f64).ok_or("Ende fehlt")?,
        a.get("z1").and_then(Value::as_f64).ok_or("Ende fehlt")?,
    );
    if !x0.is_finite() || !z0.is_finite() || !x1.is_finite() || !z1.is_finite() {
        return Err("Ungültige Wand-Koordinaten");
    }
    let (dx, dz) = ((x1 - x0).abs(), (z1 - z0).abs());
    if dx > EPS && dz > EPS {
        return Err("Wände müssen gerade verlaufen");
    }
    let len = dx.max(dz);
    let art = clean_wand_art(a.get("wand_art").and_then(Value::as_str));
    let tuer = clean_tuer(a.get("tuer").and_then(Value::as_str), &art);
    let min_len = match art.as_str() {
        "tuer" => {
            if tuer == "tuer_doppel" {
                1.75
            } else {
                0.95
            }
        }
        "fenster" => 0.70,
        _ => 0.45,
    };
    if len < min_len {
        return Err(match art.as_str() {
            "tuer" => "Wand zu kurz für Tür",
            "fenster" => "Wand zu kurz für Fenster",
            _ => "Wand ist zu kurz",
        });
    }
    let (rx, rz) = (spec.breite * 0.5 + EPS, spec.tiefe * 0.5 + EPS);
    if x0.abs() > rx || x1.abs() > rx || z0.abs() > rz || z1.abs() > rz {
        return Err("Wand liegt außerhalb des Raums");
    }
    let cx = (x0 + x1) * 0.5;
    let cz = (z0 + z1) * 0.5;
    if blocks_door(cx, cz, dx * 0.5 + 0.08, dz * 0.5 + 0.08, spec) {
        return Err("Eingangstür muss frei bleiben");
    }
    let rate = wand_rate(&art);
    let cost = (len.ceil() as i64).max(1) * rate;
    if bar < cost {
        return Err("Dafür reicht dein Bargeld nicht");
    }
    let uid = format!("w{}", stand.naechste_id);
    stand.naechste_id += 1;
    stand.waende.push(WandSegment {
        uid,
        x0: round2(x0),
        z0: round2(z0),
        x1: round2(x1),
        z1: round2(z1),
        art,
        tuer,
    });
    Ok((cost, 0))
}

fn act_wand_entfernen(stand: &mut WohnungStand, a: &Value) -> Result<(i64, i64), &'static str> {
    let uid = a.get("uid").and_then(Value::as_str).unwrap_or("");
    let idx = stand
        .waende
        .iter()
        .position(|w| w.uid == uid)
        .ok_or("Wand nicht gefunden")?;
    let w = stand.waende.remove(idx);
    Ok((0, (wand_preis(&w) * VERKAUF_PROZENT) / 100))
}

/// What building `w` cost.
pub(super) fn wand_preis(w: &WandSegment) -> i64 {
    let len = (w.x1 - w.x0).abs().max((w.z1 - w.z0).abs());
    (len.ceil() as i64).max(1) * wand_rate(&w.art)
}

fn act_wand_abreissen(
    stand: &mut WohnungStand,
    spec: RaumSpec,
    a: &Value,
    bar: i64,
) -> Result<(i64, i64), &'static str> {
    if super::hausraeume::ist(&stand.typ) {
        return Err(WAENDE_DES_HAUSES);
    }
    if stand.abriss.len() >= MAX_ABRISS {
        return Err("Maximale Abriss-Anzahl erreicht");
    }
    if bar < ABRISS_PREIS {
        return Err("Dafür reicht dein Bargeld nicht");
    }
    let (x0, z0) = (
        a.get("x0")
            .and_then(Value::as_f64)
            .ok_or("Position fehlt")?,
        a.get("z0")
            .and_then(Value::as_f64)
            .ok_or("Position fehlt")?,
    );
    let (x1, z1) = (
        a.get("x1").and_then(Value::as_f64).unwrap_or(x0),
        a.get("z1").and_then(Value::as_f64).unwrap_or(z0),
    );
    if !x0.is_finite() || !z0.is_finite() || !x1.is_finite() || !z1.is_finite() {
        return Err("Ungültige Koordinaten");
    }
    let pad = 0.28;
    let (bx0, bx1) = (x0.min(x1) - pad, x0.max(x1) + pad);
    let (bz0, bz1) = (z0.min(z1) - pad, z0.max(z1) + pad);
    // Keep outer walls intact (0.18 m safety margin from room boundary).
    let (mx, mz) = (spec.breite * 0.5 - 0.18, spec.tiefe * 0.5 - 0.18);
    let (cx0, cx1) = (bx0.clamp(-mx, mx), bx1.clamp(-mx, mx));
    let (cz0, cz1) = (bz0.clamp(-mz, mz), bz1.clamp(-mz, mz));
    if cx1 - cx0 < 0.15 || cz1 - cz0 < 0.15 {
        return Err("Außenwände können nicht abgerissen werden");
    }
    let uid = format!("a{}", stand.naechste_id);
    stand.naechste_id += 1;
    stand.abriss.push(AbrissBox {
        uid,
        x0: round2(cx0),
        z0: round2(cz0),
        x1: round2(cx1),
        z1: round2(cz1),
    });
    Ok((ABRISS_PREIS, 0))
}

fn wand_rate(art: &str) -> i64 {
    match art {
        "halb" => HALB_WAND_PREIS_PRO_M,
        "tuer" => TUER_WAND_PREIS_PRO_M,
        "fenster" => 40,
        _ => WAND_PREIS_PRO_M,
    }
}

fn clean_wand_art(raw: Option<&str>) -> String {
    match raw.unwrap_or("voll") {
        "halb" => "halb".to_string(),
        "tuer" => "tuer".to_string(),
        "fenster" => "fenster".to_string(),
        _ => "voll".to_string(),
    }
}

fn clean_tuer(raw: Option<&str>, art: &str) -> String {
    if art == "tuer" {
        let s = raw.unwrap_or("tuer_holz_glatt").trim();
        return if s.starts_with("tuer_") && kat::moebel_by_id(s).is_some() {
            s.to_string()
        } else {
            "tuer_holz_glatt".to_string()
        };
    }
    if art == "fenster" {
        let s = raw.unwrap_or("fenster_gross_6").trim();
        return if s.starts_with("fenster_") && kat::moebel_by_id(s).is_some() {
            s.to_string()
        } else {
            "fenster_gross_6".to_string()
        };
    }
    String::new()
}

pub(super) fn build_stueck(
    uid: String,
    def: &MoebelDef,
    a: &Value,
) -> Result<Stueck, &'static str> {
    let x = a.get("x").and_then(Value::as_f64).ok_or("Position fehlt")?;
    let z = a.get("z").and_then(Value::as_f64).ok_or("Position fehlt")?;
    let y = a.get("y").and_then(Value::as_f64).unwrap_or(BODEN_Y);
    if !x.is_finite() || !y.is_finite() || !z.is_finite() {
        return Err("Ungültige Koordinaten");
    }
    let rot = as_i64(a.get("rot")).unwrap_or(0).rem_euclid(4);
    let farbe = clean_farbe(a.get("farbe").and_then(Value::as_str));
    let wand = if def.montage == "wand" {
        clean_wand(a.get("wand").and_then(Value::as_str))
    } else {
        String::new()
    };
    let auf = if def.aufstellbar {
        clean_uid(a.get("auf").and_then(Value::as_str))
    } else {
        String::new()
    };
    Ok(Stueck {
        uid,
        teil: def.id.to_string(),
        x: round2(x),
        y: if def.montage == "wand" {
            round2(y)
        } else {
            BODEN_Y
        },
        z: round2(z),
        rot,
        farbe,
        wand,
        auf,
        motiv: motiv::lesen(&def.id, a.get("motiv")),
    })
}

/// Validates bounds, door clearance and layer-aware collisions.
pub fn pruefen(
    st: &Stueck,
    def: &MoebelDef,
    spec: RaumSpec,
    alle: &[Stueck],
    ignore_uid: Option<&str>,
) -> Result<(), &'static str> {
    let (hx, hz) = half_size(def, st.rot);
    let (rx, rz) = (spec.breite * 0.5, spec.tiefe * 0.5);
    if st.x - hx < -rx - EPS
        || st.x + hx > rx + EPS
        || st.z - hz < -rz - EPS
        || st.z + hz > rz + EPS
    {
        return Err("Passt nicht in den Raum");
    }
    decke::pruefen(st, def, spec, alle, ignore_uid)?;
    if def.montage == "wand" {
        return pruefen_wand(st, def, spec, alle, ignore_uid);
    }
    if !st.auf.is_empty() {
        return auf::pruefen_auf(st, def, alle, ignore_uid);
    }
    if def.montage == "boden" && blocks_door(st.x, st.z, hx, hz, spec) {
        return Err("Eingangstür muss frei bleiben");
    }
    for o in alle {
        if ignore_uid == Some(o.uid.as_str()) {
            continue;
        }
        let Some(odef) = kat::moebel_by_id(&o.teil) else {
            continue;
        };
        if odef.montage != def.montage || !o.auf.is_empty() {
            continue;
        }
        let (ohx, ohz) = half_size(odef, o.rot);
        let overlap_x = (st.x - o.x).abs() < hx + ohx - EPS;
        let overlap_z = (st.z - o.z).abs() < hz + ohz - EPS;
        if overlap_x
            && overlap_z
            && !super::einrichtung_richtung::untergeschoben((st, def), (o, odef))
        {
            return Err("Dort steht schon etwas");
        }
    }
    Ok(())
}

fn pruefen_wand(
    st: &Stueck,
    def: &MoebelDef,
    spec: RaumSpec,
    alle: &[Stueck],
    ignore_uid: Option<&str>,
) -> Result<(), &'static str> {
    if st.wand.is_empty() {
        return Err("Muss an einer Wand hängen");
    }
    if st.y < 0.25 || st.y + def.hoehe > spec.hoehe + EPS {
        return Err("Wandhöhe ungültig");
    }
    let (hx, hz) = half_size(def, st.rot);
    for o in alle {
        if ignore_uid == Some(o.uid.as_str()) || o.wand != st.wand {
            continue;
        }
        let Some(odef) = kat::moebel_by_id(&o.teil) else {
            continue;
        };
        let (ohx, ohz) = half_size(odef, o.rot);
        let along = if st.wand == "-x" || st.wand == "+x" {
            (st.z - o.z).abs() < hz + ohz - EPS
        } else {
            (st.x - o.x).abs() < hx + ohx - EPS
        };
        let vert = st.y < o.y + odef.hoehe - EPS && o.y < st.y + def.hoehe - EPS;
        if along && vert {
            return Err("An dieser Wandstelle hängt schon etwas");
        }
    }
    Ok(())
}

fn blocks_door(x: f64, z: f64, hx: f64, hz: f64, spec: RaumSpec) -> bool {
    let dx = (x - spec.tuer_x).abs() < hx + TUER_FREI_HALB - EPS;
    let dz = z - hz < spec.tuer_z + TUER_FREI_TIEFE - EPS;
    dx && dz
}

pub(super) fn half_size(def: &MoebelDef, rot: i64) -> (f64, f64) {
    if rot.rem_euclid(2) == 1 {
        (def.tiefe * 0.5, def.breite * 0.5)
    } else {
        (def.breite * 0.5, def.tiefe * 0.5)
    }
}

fn clean_surface(raw: Option<&str>, art: &str, fallback: &str) -> String {
    match raw.and_then(kat::oberflaeche_by_id) {
        Some(o) if o.art == art => o.id.to_string(),
        _ => fallback.to_string(),
    }
}

pub(super) fn clean_farbe(raw: Option<&str>) -> String {
    let s = raw.unwrap_or("standard").trim();
    if FARBEN.contains(&s) {
        return s.to_string();
    }
    // Accept curated hex swatches from `farbzonen_json`, e.g. `#22e7ff` or `#4a3a2c|#ff2fd0`.
    let parts: Vec<&str> = s.split('|').collect();
    if !parts.is_empty()
        && parts.len() <= 2
        && parts.iter().all(|p| p.is_empty() || is_hex_color(p))
    {
        return s.to_string();
    }
    "standard".to_string()
}

fn is_hex_color(s: &str) -> bool {
    let b = s.as_bytes();
    b.len() == 7 && b[0] == b'#' && b[1..].iter().all(u8::is_ascii_hexdigit)
}

fn clean_uid(raw: Option<&str>) -> String {
    let s = raw.unwrap_or("").trim();
    if s.len() <= 24 && s.chars().all(|c| c.is_ascii_alphanumeric()) {
        s.to_string()
    } else {
        String::new()
    }
}

fn clean_wand(raw: Option<&str>) -> String {
    match raw.unwrap_or("") {
        "-x" | "+x" | "-z" | "+z" => raw.unwrap().to_string(),
        _ => String::new(),
    }
}

pub(super) fn as_i64(v: Option<&Value>) -> Option<i64> {
    let v = v?;
    v.as_i64().or_else(|| {
        v.as_f64()
            .filter(|f| f.is_finite())
            .map(|f| f.round() as i64)
    })
}

fn as_u64(v: Option<&Value>) -> Option<u64> {
    as_i64(v).and_then(|n| u64::try_from(n).ok())
}

fn round2(v: f64) -> f64 {
    (v * 100.0).round() / 100.0
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn all_starter_spilunken_are_valid() {
        for r in kat::RAEUME {
            let st = standard_stand(r.typ);
            assert!(!st.moebel.is_empty(), "empty starter for {}", r.typ);
            for m in &st.moebel {
                let def = kat::moebel_by_id(&m.teil).expect("known part");
                pruefen(m, def, *r, &st.moebel, Some(&m.uid))
                    .unwrap_or_else(|e| panic!("{} invalid {}: {e}", r.typ, m.teil));
                assert!(
                    m.teil.ends_with("_schrott"),
                    "{} not shabby: {}",
                    r.typ,
                    m.teil
                );
            }
            assert!(st.moebel.iter().any(|m| m.teil == "spiegel_schrott"));
            assert_eq!(st.waende.len(), 2, "bathroom walls for {}", r.typ);
        }
    }

    #[test]
    fn starter_keeps_the_middle_free() {
        // Starter pieces stand against the walls; the centre of larger rooms stays walkable.
        for r in kat::RAEUME.iter().filter(|r| r.tiefe >= 6.0) {
            for (teil, x, _, z, _, _) in kat::start_spilunke(r.typ) {
                assert!(
                    (x * x + z * z).sqrt() > 1.2,
                    "{} in the middle of {}",
                    teil,
                    r.typ
                );
            }
        }
    }

    #[test]
    fn buy_move_sell_and_surface_work() {
        let mut w = Wohnungen::default();
        let res = anwenden(
            &mut w,
            "p1",
            "innen/wohnen/einzimmer",
            &json!({"art": "setzen", "teil": "stuhl_billig", "x": 0.0, "z": 0.0, "rot": 0}),
            100,
        )
        .unwrap();
        assert_eq!(res.kosten, 15);
        let uid = res.stand.moebel.last().unwrap().uid.clone();
        let mv = anwenden(
            &mut w,
            "p1",
            "innen/wohnen/einzimmer",
            &json!({"art": "bewegen", "uid": uid, "x": 0.2, "z": -0.5, "rot": 2, "farbe": "cyan"}),
            85,
        )
        .unwrap();
        assert_eq!(mv.kosten, 0);
        let sold = anwenden(
            &mut w,
            "p1",
            "innen/wohnen/einzimmer",
            &json!({"art": "entfernen", "uid": uid}),
            85,
        )
        .unwrap();
        assert_eq!(sold.erstattung, 10);
        let wall = anwenden(
            &mut w,
            "p1",
            "innen/wohnen/einzimmer",
            &json!({"art": "oberflaeche", "oberflaeche": "wand_cyber"}),
            200,
        )
        .unwrap();
        assert_eq!(wall.kosten, 130);
        assert_eq!(wall.stand.wand, "wand_cyber");
    }

    #[test]
    fn rejects_door_block_and_wall_height_out_of_range() {
        let mut w = Wohnungen::default();
        assert!(
            anwenden(
                &mut w,
                "p1",
                "innen/wohnen/einzimmer",
                &json!({"art": "setzen", "teil": "stuhl_billig", "x": -2.5, "z": -4.1, "rot": 0}),
                500,
            )
            .is_err()
        );
        assert!(anwenden(
            &mut w, "p1", "innen/wohnen/einzimmer",
            &json!({"art": "setzen", "teil": "wandbild_billig", "x": -3.46, "y": 3.4, "z": 0.0, "rot": 1, "wand": "-x"}),
            500,
        ).is_err());
    }

    #[test]
    fn round_trip_json() {
        let mut w = Wohnungen::default();
        sicherstellen(&mut w, "anna", "innen/wohnen/einzimmer");
        let parsed = lesen(&json!(w));
        assert_eq!(parsed, w);
    }

    #[test]
    fn preserves_float_encoded_rotations_from_godot_json() {
        let raw = json!({
            "eintraege": {
                "anna": {
                    "typ": "innen/wohnen/einzimmer",
                    "masse": 2.0,
                    "wand": "wand_spilunke",
                    "boden": "boden_spilunke",
                    "rev": 2.0,
                    "naechste_id": 15.0,
                    "moebel": [{
                        "uid": "m3",
                        "teil": "kueche_billig",
                        "x": -2.1,
                        "y": 0.05,
                        "z": -0.3,
                        "rot": 1.0,
                        "farbe": "standard",
                        "wand": ""
                    }]
                }
            }
        });
        let w = lesen(&raw);
        let st = &w.eintraege["anna"];
        assert_eq!(st.rev, 2);
        assert_eq!(st.naechste_id, 15);
        assert_eq!(st.moebel[0].rot, 1);
    }
}
