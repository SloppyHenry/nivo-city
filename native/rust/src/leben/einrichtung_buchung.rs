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
use super::moebel_katalog::{self as kat, RaumSpec};

pub const MAX_BUCHUNGEN: usize = 24;

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Buchung {
    /// Uid of the piece, wall or break-through, or `"oberflaeche:wand"` / `"oberflaeche:boden"`.
    pub ziel: String,
    /// `"kauf"` or `"verkauf"`.
    pub art: String,
    /// Money paid (purchase) or received (sale).
    pub betrag: i64,
    /// Surface before the purchase of a new one.
    pub vorher: String,
    /// Sold pieces (the carrier first, then what stood on it).
    pub moebel: Vec<Stueck>,
    /// Sold wall.
    pub waende: Vec<WandSegment>,
}

/// Notes the deal of action `art` from the change `vorher` -> `stand`.
pub fn merken(art: &str, vorher: &WohnungStand, stand: &mut WohnungStand, kosten: i64, erst: i64) {
    let b = match art {
        "setzen" => stand.moebel.last().map(|m| kauf(&m.uid, kosten, "")),
        "wand_bauen" => stand.waende.last().map(|w| kauf(&w.uid, kosten, "")),
        "wand_abreissen" => stand.abriss.last().map(|a| kauf(&a.uid, kosten, "")),
        "oberflaeche" if stand.wand != vorher.wand => {
            Some(kauf("oberflaeche:wand", kosten, &vorher.wand))
        }
        "oberflaeche" if stand.boden != vorher.boden => {
            Some(kauf("oberflaeche:boden", kosten, &vorher.boden))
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
    if let Some(b) = b {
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
        betrag,
        vorher: vorher.to_string(),
        moebel: Vec::new(),
        waende: Vec::new(),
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
    let res = if b.art == "kauf" {
        kauf_zurueck(stand, &b)?
    } else {
        verkauf_zurueck(stand, spec, &b, bar)?
    };
    stand.buchungen.pop();
    Ok(res)
}

fn kauf_zurueck(stand: &mut WohnungStand, b: &Buchung) -> Result<(i64, i64), &'static str> {
    if let Some(art) = b.ziel.strip_prefix("oberflaeche:") {
        let alt = kat::oberflaeche_by_id(&b.vorher)
            .filter(|o| o.art == art)
            .ok_or("Das lässt sich nicht mehr zurücknehmen")?;
        if art == "wand" {
            stand.wand = alt.id.to_string();
        } else {
            stand.boden = alt.id.to_string();
        }
    } else if let Some(i) = stand.moebel.iter().position(|m| m.uid == b.ziel) {
        if stand.moebel.iter().any(|m| m.auf == b.ziel) {
            return Err("Erst die Sachen darauf wegnehmen");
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
        pruefen(st, def, spec, &neu, None)?;
        neu.push(st.clone());
    }
    stand.moebel = neu;
    stand.waende.extend(b.waende.iter().cloned());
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
    if art != "kauf" && art != "verkauf" {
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
        betrag: as_i64(v.get("betrag")).unwrap_or(0).max(0),
        vorher: text("vorher"),
        moebel: list("moebel").iter().filter_map(lesen_stueck).collect(),
        waende: list("waende").iter().filter_map(lesen_wand).collect(),
    })
}

#[cfg(test)]
mod tests {
    use serde_json::{Value, json};

    use super::super::einrichtung::{self, Wohnungen};

    const TYP: &str = "innen/wohnen/loft";

    fn tun(w: &mut Wohnungen, a: Value, bar: i64) -> Result<einrichtung::Ergebnis, &'static str> {
        einrichtung::anwenden(w, "a", TYP, &a, bar)
    }

    fn neu() -> Wohnungen {
        let mut w = Wohnungen::default();
        einrichtung::sicherstellen(&mut w, "a", TYP).moebel.clear();
        w
    }

    #[test]
    fn taking_back_a_purchase_refunds_the_full_price() {
        let mut w = neu();
        let r = tun(
            &mut w,
            json!({"art": "setzen", "teil": "sofa_solide", "x": 0.0, "z": 1.0}),
            5000,
        )
        .unwrap();
        let uid = r.stand.moebel.last().unwrap().uid.clone();
        assert_eq!(r.kosten, 180);
        let back = tun(&mut w, json!({"art": "zuruecknehmen", "ziel": uid}), 0).unwrap();
        assert_eq!((back.kosten, back.erstattung), (0, 180));
        assert!(back.stand.moebel.is_empty());
        assert!(back.stand.buchungen.is_empty());
    }

    #[test]
    fn only_the_last_deal_and_only_with_its_target() {
        let mut w = neu();
        tun(
            &mut w,
            json!({"art": "setzen", "teil": "sofa_solide", "x": 0.0, "z": 1.0}),
            5000,
        )
        .unwrap();
        let r = tun(
            &mut w,
            json!({"art": "setzen", "teil": "stuhl_holz", "x": 2.0, "z": 1.0}),
            5000,
        )
        .unwrap();
        let first = r.stand.moebel[0].uid.clone();
        let wrong = tun(&mut w, json!({"art": "zuruecknehmen", "ziel": first}), 0);
        assert_eq!(wrong.unwrap_err(), "Das lässt sich nicht mehr zurücknehmen");
        let none = tun(&mut w, json!({"art": "zuruecknehmen"}), 0);
        assert!(none.is_err());
    }

    #[test]
    fn taking_back_a_sale_costs_what_it_brought_and_restores_the_uid() {
        let mut w = neu();
        let r = tun(
            &mut w,
            json!({"art": "setzen", "teil": "sofa_solide", "x": 0.0, "z": 1.0}),
            5000,
        )
        .unwrap();
        let uid = r.stand.moebel[0].uid.clone();
        let sold = tun(&mut w, json!({"art": "entfernen", "uid": uid}), 0).unwrap();
        assert_eq!(sold.erstattung, 126);
        let poor = tun(&mut w, json!({"art": "zuruecknehmen", "ziel": uid}), 10);
        assert_eq!(poor.unwrap_err(), "Dafür reicht dein Bargeld nicht");
        let back = tun(&mut w, json!({"art": "zuruecknehmen", "ziel": uid}), 1000).unwrap();
        assert_eq!((back.kosten, back.erstattung), (126, 0));
        assert_eq!(back.stand.moebel[0].uid, uid);
        // and then the purchase below it, in full
        let first = tun(&mut w, json!({"art": "zuruecknehmen", "ziel": uid}), 0).unwrap();
        assert_eq!(first.erstattung, 180);
    }

    #[test]
    fn stack_read_back_from_godot_json_keeps_the_money() {
        // Godot's JSON turns every number into a float ("180.0").
        let mut w = neu();
        let r = tun(
            &mut w,
            json!({"art": "setzen", "teil": "sofa_solide", "x": 0.0, "z": 1.0}),
            5000,
        )
        .unwrap();
        let uid = r.stand.moebel[0].uid.clone();
        let text = serde_json::to_string(&w)
            .unwrap()
            .replace("\"betrag\":180", "\"betrag\":180.0");
        assert!(text.contains("180.0"));
        let mut again = einrichtung::lesen(&serde_json::from_str(&text).unwrap());
        let back = tun(&mut again, json!({"art": "zuruecknehmen", "ziel": uid}), 0).unwrap();
        assert_eq!(back.erstattung, 180);
    }

    #[test]
    fn surfaces_walls_and_stored_stack_round_trip() {
        let mut w = neu();
        let r = tun(
            &mut w,
            json!({"art": "oberflaeche", "oberflaeche": "boden_parkett"}),
            5000,
        )
        .unwrap();
        let alt = einrichtung::standard_stand(TYP).boden;
        let back = tun(
            &mut w,
            json!({"art": "zuruecknehmen", "ziel": "oberflaeche:boden"}),
            0,
        )
        .unwrap();
        assert_eq!(back.erstattung, r.kosten);
        assert_eq!(back.stand.boden, alt);
        let wall = json!({"art": "wand_bauen", "wand_art": "voll", "x0": -1.0, "z0": 0.0, "x1": 1.0, "z1": 0.0});
        let r = tun(&mut w, wall, 5000).unwrap();
        let wuid = r.stand.waende.last().unwrap().uid.clone();
        tun(&mut w, json!({"art": "wand_entfernen", "uid": wuid}), 0).unwrap();
        let text = serde_json::to_value(&w).unwrap();
        let mut again = einrichtung::lesen(&text);
        assert_eq!(again.eintraege["a"].buchungen.len(), 2);
        let back = tun(
            &mut again,
            json!({"art": "zuruecknehmen", "ziel": wuid}),
            1000,
        )
        .unwrap();
        assert!(back.stand.waende.iter().any(|x| x.uid == wuid));
    }
}
