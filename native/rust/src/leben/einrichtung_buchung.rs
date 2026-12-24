//! Taking back the last deals of an apartment at the same money (the editor's undo).
//!
//! Every purchase and sale is noted on a short stack (`WohnungStand::buchungen`). The action
//! `zuruecknehmen` only works on the top entry and only when its `ziel` matches, so the money
//! of exactly that deal goes back: a purchase is refunded in full, a sale is bought back at the
//! price it brought. Older deals are only undone as normal purchases and sales.

use serde::Serialize;
use serde_json::Value;

use super::einrichtung::{
    MAX_MOEBEL, MAX_WAENDE, Stueck, WandSegment, WohnungStand, as_i64, lesen_stueck, lesen_wand,
    pruefen,
};
use super::einrichtung_flaechen as flaechen;
use super::moebel_katalog::{self as kat, RaumSpec};
use super::moebel_lager::{self as lager, Lager};

pub const MAX_BUCHUNGEN: usize = 24;

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Buchung {
    /// Uid of the piece, wall or break-through, or `"oberflaeche:"` with the kind
    /// (`wand`, `boden`, `decke`) or the area (`einrichtung_bereiche.rs`).
    pub ziel: String,
    /// `"kauf"`, `"verkauf"` or `"einlagern"` (pieces went into the storage).
    pub art: String,
    /// The purchase took a piece from the storage instead of money.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub lager: bool,
    /// Money paid (purchase) or received (sale).
    pub betrag: i64,
    /// Surface before the purchase of a new one.
    pub vorher: String,
    /// Sold pieces (the carrier first, then what stood on it).
    pub moebel: Vec<Stueck>,
    /// Sold wall.
    pub waende: Vec<WandSegment>,
    /// The areas with a surface of their own before a deal that changed them.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub flaechen: Option<flaechen::Karte>,
}

/// Notes the deal of action `art` from the change `vorher` -> `stand`; `aus_lager`: the
/// placed piece came from the storage.
pub fn merken(
    (art, aktion): (&str, &Value),
    vorher: &WohnungStand,
    stand: &mut WohnungStand,
    (kosten, erst): (i64, i64),
    aus_lager: bool,
) {
    let b = match art {
        "setzen" => stand.moebel.last().map(|m| Buchung {
            lager: aus_lager,
            ..kauf(&m.uid, kosten, "")
        }),
        "einlagern" => verkauf_moebel(vorher, stand, 0).map(|b| Buchung {
            art: "einlagern".to_string(),
            ..b
        }),
        "wand_bauen" => stand.waende.last().map(|w| kauf(&w.uid, kosten, "")),
        "wand_abreissen" => stand.abriss.last().map(|a| kauf(&a.uid, kosten, "")),
        "oberflaeche" if flaechen::geaendert(vorher, stand) => {
            flaechen::buchungsziel(vorher, aktion).map(|(ziel, alt)| kauf(&ziel, kosten, &alt))
        }
        "entfernen" => verkauf_moebel(vorher, stand, erst),
        "wand_entfernen" => vorher
            .waende
            .iter()
            .find(|w| !stand.waende.iter().any(|n| n.uid == w.uid))
            .map(|w| Buchung {
                waende: vec![w.clone()],
                ..verkauf(&w.uid, erst)
            }),
        _ => None,
    };
    if let Some(mut b) = b {
        if stand.flaechen != vorher.flaechen {
            b.flaechen = Some(vorher.flaechen.clone());
        }
        stand.buchungen.push(b);
        if stand.buchungen.len() > MAX_BUCHUNGEN {
            stand.buchungen.remove(0);
        }
    }
}

fn kauf(ziel: &str, betrag: i64, vorher: &str) -> Buchung {
    Buchung {
        ziel: ziel.to_string(),
        art: "kauf".to_string(),
        lager: false,
        betrag,
        vorher: vorher.to_string(),
        moebel: Vec::new(),
        waende: Vec::new(),
        flaechen: None,
    }
}

fn verkauf(ziel: &str, betrag: i64) -> Buchung {
    Buchung {
        art: "verkauf".to_string(),
        ..kauf(ziel, betrag, "")
    }
}

fn verkauf_moebel(vorher: &WohnungStand, stand: &WohnungStand, erst: i64) -> Option<Buchung> {
    let weg: Vec<Stueck> = vorher
        .moebel
        .iter()
        .filter(|m| !stand.moebel.iter().any(|n| n.uid == m.uid))
        .cloned()
        .collect();
    let head = weg
        .iter()
        .find(|m| m.auf.is_empty() || !weg.iter().any(|c| c.uid == m.auf))?;
    let mut sorted = vec![head.clone()];
    sorted.extend(weg.iter().filter(|m| m.uid != head.uid).cloned());
    Some(Buchung {
        moebel: sorted,
        ..verkauf(&head.uid, erst)
    })
}

/// Takes back the top deal if `ziel` names it: `(kosten, erstattung)`.
pub fn zuruecknehmen(
    stand: &mut WohnungStand,
    spec: RaumSpec,
    a: &Value,
    bar: i64,
    l: &mut Lager,
) -> Result<(i64, i64), &'static str> {
    let ziel = a.get("ziel").and_then(Value::as_str).unwrap_or("");
    let b = stand
        .buchungen
        .last()
        .cloned()
        .ok_or("Nichts mehr zum Zurücknehmen")?;
    if b.ziel != ziel || ziel.is_empty() {
        return Err("Das lässt sich nicht mehr zurücknehmen");
    }
    let res = match b.art.as_str() {
        "kauf" => kauf_zurueck(stand, &b, l)?,
        "einlagern" => {
            let mut neu = l.clone();
            for m in &b.moebel {
                if !lager::nehmen_genau(&mut neu, &m.teil, &m.farbe, 1) {
                    return Err("Das liegt nicht mehr im Lager");
                }
            }
            let r = verkauf_zurueck(stand, spec, &b, i64::MAX)?;
            *l = neu;
            r
        }
        _ => verkauf_zurueck(stand, spec, &b, bar)?,
    };
    stand.buchungen.pop();
    Ok(res)
}

fn kauf_zurueck(
    stand: &mut WohnungStand,
    b: &Buchung,
    l: &mut Lager,
) -> Result<(i64, i64), &'static str> {
    if let Some(ziel) = b.ziel.strip_prefix("oberflaeche:") {
        flaechen::zurueck(stand, ziel, &b.vorher, b.flaechen.as_ref())?;
    } else if let Some(i) = stand.moebel.iter().position(|m| m.uid == b.ziel) {
        if stand.moebel.iter().any(|m| m.auf == b.ziel) {
            return Err("Erst die Sachen darauf wegnehmen");
        }
        if b.lager && !lager::legen(l, &stand.moebel[i].teil, &stand.moebel[i].farbe, 1) {
            return Err("Dein Möbellager ist voll");
        }
        stand.moebel.remove(i);
    } else if let Some(i) = stand.waende.iter().position(|w| w.uid == b.ziel) {
        stand.waende.remove(i);
    } else if let Some(i) = stand.abriss.iter().position(|x| x.uid == b.ziel) {
        stand.abriss.remove(i);
    } else {
        return Err("Das gibt es nicht mehr");
    }
    Ok((0, b.betrag))
}

fn verkauf_zurueck(
    stand: &mut WohnungStand,
    spec: RaumSpec,
    b: &Buchung,
    bar: i64,
) -> Result<(i64, i64), &'static str> {
    if bar < b.betrag {
        return Err("Dafür reicht dein Bargeld nicht");
    }
    if stand.moebel.len() + b.moebel.len() > MAX_MOEBEL
        || stand.waende.len() + b.waende.len() > MAX_WAENDE
    {
        return Err("Die Wohnung ist voll");
    }
    let mut neu = stand.moebel.clone();
    for st in &b.moebel {
        let def = kat::moebel_by_id(&st.teil).ok_or("Unbekanntes Möbelstück")?;
        if neu.iter().any(|m| m.uid == st.uid) {
            return Err("Das lässt sich nicht mehr zurücknehmen");
        }
        let mut st = st.clone();
        super::einrichtung_decke::hoehe(&mut st, def, spec);
        pruefen(&st, def, spec, &neu, None)?;
        neu.push(st);
    }
    stand.moebel = neu;
    stand.waende.extend(b.waende.iter().cloned());
    if let Some(f) = &b.flaechen {
        stand.flaechen = f.clone();
    }
    Ok((b.betrag, 0))
}

/// Reads the stored stack (broken entries are skipped).
pub fn lesen(v: Option<&Value>) -> Vec<Buchung> {
    let Some(arr) = v.and_then(Value::as_array) else {
        return Vec::new();
    };
    arr.iter()
        .rev()
        .take(MAX_BUCHUNGEN)
        .rev()
        .filter_map(lesen_eine)
        .collect()
}

fn lesen_eine(v: &Value) -> Option<Buchung> {
    let text = |k: &str| v.get(k).and_then(Value::as_str).unwrap_or("").to_string();
    let art = text("art");
    if !matches!(art.as_str(), "kauf" | "verkauf" | "einlagern") {
        return None;
    }
    let list = |k: &str| {
        v.get(k)
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default()
    };
    Some(Buchung {
        ziel: text("ziel"),
        art,
        lager: v.get("lager").and_then(Value::as_bool).unwrap_or(false),
        betrag: as_i64(v.get("betrag")).unwrap_or(0).max(0),
        vorher: text("vorher"),
        moebel: list("moebel").iter().filter_map(lesen_stueck).collect(),
        waende: list("waende").iter().filter_map(lesen_wand).collect(),
        flaechen: v.get("flaechen").map(|f| flaechen::lesen(Some(f))),
    })
}

#[cfg(test)]
#[path = "einrichtung_buchung_tests.rs"]
mod tests;
