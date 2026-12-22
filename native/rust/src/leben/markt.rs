//! The order market (docs/concepts/PHASE3_MARKT.md): players post orders for each other,
//! the pay is held in escrow until the client confirms the work.
//!
//! One market per world. Nothing ticks: deadlines are settled when someone looks. The caller
//! books money and sends notes as the returned [`Folge`]s say; taking the escrow when posting is
//! also the caller's job (`lohn` from the cash, reason `treuhand:<id>`).

use serde::{Deserialize, Serialize};
use serde_json::Value;

use super::post;

pub const MAX_AUFTRAEGE: usize = 200;
/// Orders a player may have posted and not yet closed.
pub const MAX_EIGENE: usize = 5;
/// Orders a player may have taken at once.
pub const MAX_ANGENOMMEN: usize = 3;
pub const MAX_TITEL: usize = 60;
pub const MIN_LOHN: i64 = 1;
pub const MAX_LOHN: i64 = 100_000;
/// Run time of an order in days.
pub const MAX_TAGE: i64 = 14;
const TAG: i64 = 86_400;
/// A reported order the client neither confirms nor rejects is paid after this many seconds.
pub const BESTAETIGEN_FRIST: i64 = 3 * TAG;
pub const ARTEN: [&str; 4] = ["bauen", "besorgen", "liefern", "sonstiges"];
/// The rejection that settles a reported order instead of sending it back again: the escrow is
/// split, the contractor gets the larger half (no standing), the client the rest.
pub const MAX_ABLEHNUNGEN: u32 = 2;
/// Fee for posting an order (CR); taken with the escrow and never refunded.
pub const EINSTELL_GEBUEHR: i64 = 2;
/// Percent of a payout to the contractor the market keeps (rounded down).
pub const AUSZAHL_PROZENT: i64 = 2;
/// Standing the contractor gains with a confirmed order.
pub const ANSEHEN_JE_AUFTRAG: i64 = 1;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Status {
    Offen,
    Angenommen,
    Gemeldet,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Auftrag {
    pub id: String,
    /// The client who posted it and paid the escrow.
    pub von: String,
    pub titel: String,
    pub text: String,
    pub art: String,
    pub lohn: i64,
    pub status: Status,
    /// The contractor once taken.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub nehmer: String,
    pub erstellt: i64,
    /// Deadline (Unix seconds): open orders expire, taken ones may be withdrawn after it.
    pub bis: i64,
    /// When the contractor reported it done; 0 if not.
    #[serde(default)]
    pub gemeldet: i64,
    /// How often the client rejected a report of the current contractor.
    #[serde(default, skip_serializing_if = "ist_null")]
    pub ablehnungen: u32,
}

fn ist_null(n: &u32) -> bool {
    *n == 0
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Markt {
    pub auftraege: Vec<Auftrag>,
    /// Number of the next order id.
    pub naechste: u64,
}

impl Default for Markt {
    fn default() -> Markt {
        Markt {
            auftraege: Vec::new(),
            naechste: 1,
        }
    }
}

/// What the caller does after a change: pay `betrag` (> 0) to `an` with `grund`, raise its
/// standing by `ansehen` and send it the note `text`.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Folge {
    pub an: String,
    pub betrag: i64,
    pub grund: String,
    pub ansehen: i64,
    pub text: String,
}

impl Folge {
    fn notiz(an: &str, text: String) -> Folge {
        Folge {
            an: an.into(),
            betrag: 0,
            grund: String::new(),
            ansehen: 0,
            text,
        }
    }

    fn zahlung(an: &str, a: &Auftrag, grund: &str, ansehen: i64, text: String) -> Folge {
        Folge::teil(an, a, a.lohn, grund, ansehen, text)
    }

    fn teil(an: &str, a: &Auftrag, betrag: i64, grund: &str, ansehen: i64, text: String) -> Folge {
        Folge {
            an: an.into(),
            betrag,
            grund: format!("{grund}:{}", a.id),
            ansehen,
            text,
        }
    }
}

/// Whole numbers that Godot wrote as floats (`80.0`) become integers again.
fn ganzzahlig(v: &mut Value) {
    match v {
        Value::Number(n) => {
            if let Some(f) = n.as_f64().filter(|f| f.fract() == 0.0 && f.abs() < 9e15) {
                *v = Value::from(f as i64);
            }
        }
        Value::Object(m) => m.values_mut().for_each(ganzzahlig),
        Value::Array(a) => a.iter_mut().for_each(ganzzahlig),
        _ => {}
    }
}

/// A stored market; broken or doubled entries are dropped.
pub fn lesen(v: &Value) -> Markt {
    let mut v = v.clone();
    ganzzahlig(&mut v);
    let mut out = Markt {
        auftraege: Vec::new(),
        naechste: v["naechste"].as_u64().unwrap_or(1).max(1),
    };
    for item in v["auftraege"].as_array().into_iter().flatten() {
        let Ok(a) = serde_json::from_value::<Auftrag>(item.clone()) else {
            continue;
        };
        let gueltig = gueltig(&a) && !out.auftraege.iter().any(|b| b.id == a.id);
        if gueltig && out.auftraege.len() < MAX_AUFTRAEGE {
            out.auftraege.push(a);
        }
    }
    // Ids are never given twice.
    for a in &out.auftraege {
        if let Some(n) = a.id.strip_prefix('a').and_then(|n| n.parse::<u64>().ok()) {
            out.naechste = out.naechste.max(n + 1);
        }
    }
    out
}

fn gueltig(a: &Auftrag) -> bool {
    let genommen = a.status != Status::Offen;
    !a.id.is_empty()
        && !a.von.is_empty()
        && (MIN_LOHN..=MAX_LOHN).contains(&a.lohn)
        && ARTEN.contains(&a.art.as_str())
        && genommen == !a.nehmer.is_empty()
        && a.nehmer != a.von
        && (a.status == Status::Gemeldet) == (a.gemeldet > 0)
        && a.ablehnungen < MAX_ABLEHNUNGEN
}

/// What the contractor gets of `betrag` after the market's share.
pub fn nach_gebuehr(betrag: i64) -> i64 {
    betrag - betrag * AUSZAHL_PROZENT / 100
}

/// Posts an order of `von`, who has `bargeld` in cash. The caller then takes `lohn` into escrow
/// and [`EINSTELL_GEBUEHR`] as fee.
#[allow(clippy::too_many_arguments)]
pub fn einstellen(
    m: &mut Markt,
    von: &str,
    titel: &str,
    text: &str,
    art: &str,
    lohn: i64,
    tage: i64,
    bargeld: i64,
    jetzt: i64,
) -> Result<Auftrag, &'static str> {
    let titel = post::sauber(titel)
        .filter(|t| t.chars().count() <= MAX_TITEL && !t.contains('\n'))
        .ok_or("Der Titel ist leer oder zu lang")?;
    let text = if text.trim().is_empty() {
        String::new()
    } else {
        post::sauber(text).ok_or("Die Beschreibung ist zu lang")?
    };
    if !ARTEN.contains(&art) {
        return Err("Diese Art von Auftrag gibt es nicht");
    }
    if !(MIN_LOHN..=MAX_LOHN).contains(&lohn) {
        return Err("Der Lohn muss zwischen 1 und 100000 Gelt liegen");
    }
    if !(1..=MAX_TAGE).contains(&tage) {
        return Err("Die Laufzeit muss zwischen 1 und 14 Tagen liegen");
    }
    if lohn.saturating_add(EINSTELL_GEBUEHR) > bargeld {
        return Err("Für Lohn und Gebühr reicht dein Bargeld nicht");
    }
    if m.auftraege.iter().filter(|a| a.von == von).count() >= MAX_EIGENE {
        return Err("Du hast schon zu viele Aufträge eingestellt");
    }
    if m.auftraege.len() >= MAX_AUFTRAEGE {
        return Err("Der Auftragsmarkt ist voll");
    }
    let a = Auftrag {
        id: format!("a{}", m.naechste),
        von: von.into(),
        titel,
        text,
        art: art.into(),
        lohn,
        status: Status::Offen,
        nehmer: String::new(),
        erstellt: jetzt,
        bis: jetzt.saturating_add(tage * TAG),
        gemeldet: 0,
        ablehnungen: 0,
    };
    m.naechste += 1;
    m.auftraege.push(a.clone());
    Ok(a)
}

fn finden<'a>(m: &'a mut Markt, id: &str) -> Result<&'a mut Auftrag, &'static str> {
    m.auftraege
        .iter_mut()
        .find(|a| a.id == id)
        .ok_or("Diesen Auftrag gibt es nicht mehr")
}

/// One of the actions on an order by `wer`.
pub fn aendern(
    m: &mut Markt,
    id: &str,
    aktion: &str,
    wer: &str,
    jetzt: i64,
) -> Result<Vec<Folge>, &'static str> {
    match aktion {
        "annehmen" => annehmen(m, id, wer),
        "zurueckgeben" => zurueckgeben(m, id, wer),
        "melden" => melden(m, id, wer, jetzt),
        "bestaetigen" => bestaetigen(m, id, wer),
        "ablehnen" => ablehnen(m, id, wer),
        "zurueckziehen" => zurueckziehen(m, id, wer, jetzt),
        _ => Err("Diese Aktion gibt es nicht"),
    }
}

fn annehmen(m: &mut Markt, id: &str, wer: &str) -> Result<Vec<Folge>, &'static str> {
    let laufend = m.auftraege.iter().filter(|a| a.nehmer == wer).count();
    let a = finden(m, id)?;
    if a.von == wer {
        return Err("Deinen eigenen Auftrag kannst du nicht annehmen");
    }
    if a.status != Status::Offen {
        return Err("Den Auftrag hat schon jemand angenommen");
    }
    if laufend >= MAX_ANGENOMMEN {
        return Err("Du hast schon genug Aufträge angenommen");
    }
    a.status = Status::Angenommen;
    a.nehmer = wer.into();
    Ok(vec![Folge::notiz(
        &a.von,
        format!("Dein Auftrag „{}“ wurde angenommen.", a.titel),
    )])
}

fn zurueckgeben(m: &mut Markt, id: &str, wer: &str) -> Result<Vec<Folge>, &'static str> {
    let a = finden(m, id)?;
    if a.nehmer != wer || a.status == Status::Offen {
        return Err("Diesen Auftrag hast du nicht angenommen");
    }
    a.status = Status::Offen;
    a.nehmer.clear();
    a.gemeldet = 0;
    a.ablehnungen = 0;
    Ok(vec![Folge::notiz(
        &a.von,
        format!("„{}“ wurde zurückgegeben und ist wieder offen.", a.titel),
    )])
}

fn melden(m: &mut Markt, id: &str, wer: &str, jetzt: i64) -> Result<Vec<Folge>, &'static str> {
    let a = finden(m, id)?;
    if a.nehmer != wer || a.status != Status::Angenommen {
        return Err("Diesen Auftrag kannst du nicht als erledigt melden");
    }
    a.status = Status::Gemeldet;
    a.gemeldet = jetzt.max(1);
    Ok(vec![Folge::notiz(
        &a.von,
        format!(
            "„{}“ ist erledigt. Bitte bestätigen, dann wird der Lohn ausgezahlt.",
            a.titel
        ),
    )])
}

fn bestaetigen(m: &mut Markt, id: &str, wer: &str) -> Result<Vec<Folge>, &'static str> {
    let a = finden(m, id)?;
    if a.von != wer || a.status != Status::Gemeldet {
        return Err("Dieser Auftrag wartet nicht auf deine Bestätigung");
    }
    let a = a.clone();
    m.auftraege.retain(|b| b.id != a.id);
    Ok(vec![lohn_auszahlen(&a, "wurde bestätigt")])
}

/// The full pay of `a` to its contractor, less the market's share.
fn lohn_auszahlen(a: &Auftrag, wie: &str) -> Folge {
    let netto = nach_gebuehr(a.lohn);
    let text = format!(
        "„{}“ {wie}: {netto} Gelt für dich ({} Gelt Marktgebühr).",
        a.titel,
        a.lohn - netto
    );
    Folge::teil(&a.nehmer, a, netto, "auftrag", ANSEHEN_JE_AUFTRAG, text)
}

fn ablehnen(m: &mut Markt, id: &str, wer: &str) -> Result<Vec<Folge>, &'static str> {
    let a = finden(m, id)?;
    if a.von != wer || a.status != Status::Gemeldet {
        return Err("Dieser Auftrag wartet nicht auf deine Bestätigung");
    }
    a.ablehnungen += 1;
    if a.ablehnungen >= MAX_ABLEHNUNGEN {
        let a = a.clone();
        m.auftraege.retain(|b| b.id != a.id);
        return Ok(teilen(&a));
    }
    a.status = Status::Angenommen;
    a.gemeldet = 0;
    Ok(vec![Folge::notiz(
        &a.nehmer,
        format!(
            "„{}“ ist noch nicht erledigt, sagt der Auftraggeber. Beim nächsten Ablehnen wird der Lohn geteilt.",
            a.titel
        ),
    )])
}

/// Splits the escrow of a twice rejected order: the contractor gets the larger half.
fn teilen(a: &Auftrag) -> Vec<Folge> {
    let nehmer = nach_gebuehr(a.lohn - a.lohn / 2);
    let mut out = vec![Folge::teil(
        &a.nehmer,
        a,
        nehmer,
        "auftrag_geteilt",
        0,
        format!(
            "„{}“ wurde zweimal abgelehnt: der Lohn wird geteilt, {nehmer} Gelt für dich.",
            a.titel
        ),
    )];
    let zurueck = a.lohn / 2;
    let text = format!(
        "„{}“ ist nach der zweiten Ablehnung geschlossen: {zurueck} Gelt sind wieder bei dir.",
        a.titel
    );
    out.push(if zurueck > 0 {
        Folge::teil(&a.von, a, zurueck, "treuhand_teil", 0, text)
    } else {
        Folge::notiz(&a.von, text)
    });
    out
}

fn zurueckziehen(
    m: &mut Markt,
    id: &str,
    wer: &str,
    jetzt: i64,
) -> Result<Vec<Folge>, &'static str> {
    let a = finden(m, id)?;
    if a.von != wer {
        return Err("Das ist nicht dein Auftrag");
    }
    match a.status {
        Status::Gemeldet => {
            return Err("Der Auftrag ist als erledigt gemeldet: bitte bestätigen oder ablehnen");
        }
        Status::Angenommen if jetzt < a.bis => {
            return Err("Angenommene Aufträge lassen sich erst nach der Frist zurückziehen");
        }
        _ => {}
    }
    let a = a.clone();
    m.auftraege.retain(|b| b.id != a.id);
    let mut out = vec![Folge::zahlung(
        &a.von,
        &a,
        "treuhand_zurueck",
        0,
        format!(
            "„{}“ ist zurückgezogen, {} Gelt sind wieder bei dir.",
            a.titel, a.lohn
        ),
    )];
    if !a.nehmer.is_empty() {
        out.push(Folge::notiz(
            &a.nehmer,
            format!("„{}“ wurde nach der Frist zurückgezogen.", a.titel),
        ));
    }
    Ok(out)
}

/// Settles deadlines: open orders past their deadline go back to the client; reported orders
/// not confirmed in [`BESTAETIGEN_FRIST`] are paid to the contractor.
pub fn aufraeumen(m: &mut Markt, jetzt: i64) -> Vec<Folge> {
    let mut out = Vec::new();
    m.auftraege.retain(|a| {
        if a.status == Status::Offen && jetzt >= a.bis {
            out.push(Folge::zahlung(
                &a.von,
                a,
                "treuhand_zurueck",
                0,
                format!(
                    "„{}“ ist abgelaufen, {} Gelt sind wieder bei dir.",
                    a.titel, a.lohn
                ),
            ));
            return false;
        }
        if a.status == Status::Gemeldet && jetzt >= a.gemeldet.saturating_add(BESTAETIGEN_FRIST) {
            out.push(lohn_auszahlen(a, "gilt nach drei Tagen als bestätigt"));
            return false;
        }
        true
    });
    out
}

/// What `wer` sees: every open order and its own ones, newest first.
pub fn sicht(m: &Markt, wer: &str) -> Vec<Auftrag> {
    let mut out: Vec<Auftrag> = m
        .auftraege
        .iter()
        .filter(|a| a.status == Status::Offen || a.von == wer || a.nehmer == wer)
        .cloned()
        .collect();
    out.reverse();
    out
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    fn markt_mit(lohn: i64) -> (Markt, String) {
        let mut m = Markt::default();
        let a = einstellen(
            &mut m,
            "anna",
            "Dach bauen",
            "Ziegel rot",
            "bauen",
            lohn,
            2,
            500,
            100,
        )
        .unwrap();
        (m, a.id)
    }

    #[test]
    fn posting_checks_the_fields_and_limits() {
        let mut m = Markt::default();
        let mut neu = |titel: &str, art: &str, lohn: i64, tage: i64, bar: i64| {
            einstellen(&mut m, "anna", titel, "", art, lohn, tage, bar, 0).map(|_| ())
        };
        assert!(neu(" ", "bauen", 10, 1, 100).is_err());
        assert!(neu(&"x".repeat(MAX_TITEL + 1), "bauen", 10, 1, 100).is_err());
        assert!(neu("Holz", "klauen", 10, 1, 100).is_err());
        assert!(neu("Holz", "besorgen", 0, 1, 100).is_err());
        assert!(neu("Holz", "besorgen", 10, 15, 100).is_err());
        assert_eq!(
            neu("Holz", "besorgen", 99, 1, 100),
            Err("Für Lohn und Gebühr reicht dein Bargeld nicht")
        );
        assert_eq!(neu("Holz", "besorgen", 98, 1, 100), Ok(()));
        for _ in 1..MAX_EIGENE {
            assert_eq!(neu("Holz", "besorgen", 10, 1, 100), Ok(()));
        }
        assert!(neu("Holz", "besorgen", 10, 1, 100).is_err());
        assert_eq!(m.auftraege[0].id, "a1");
        assert_eq!(m.auftraege[0].bis, TAG);
    }

    #[test]
    fn the_whole_way_pays_the_contractor_once() {
        let (mut m, id) = markt_mit(80);
        assert!(aendern(&mut m, &id, "annehmen", "anna", 1).is_err());
        let f = aendern(&mut m, &id, "annehmen", "ben", 1).unwrap();
        assert_eq!((f[0].an.as_str(), f[0].betrag), ("anna", 0));
        assert!(aendern(&mut m, &id, "annehmen", "cem", 1).is_err());
        assert!(aendern(&mut m, &id, "bestaetigen", "anna", 1).is_err());
        aendern(&mut m, &id, "melden", "ben", 5).unwrap();
        aendern(&mut m, &id, "ablehnen", "anna", 6).unwrap();
        assert_eq!(m.auftraege[0].status, Status::Angenommen);
        aendern(&mut m, &id, "melden", "ben", 7).unwrap();
        let f = aendern(&mut m, &id, "bestaetigen", "anna", 8).unwrap();
        assert_eq!(f[0].an, "ben");
        assert_eq!((f[0].betrag, f[0].ansehen), (79, ANSEHEN_JE_AUFTRAG));
        assert_eq!(f[0].grund, format!("auftrag:{id}"));
        assert!(m.auftraege.is_empty());
        assert!(aendern(&mut m, &id, "bestaetigen", "anna", 9).is_err());
    }

    #[test]
    fn the_second_rejection_splits_the_escrow() {
        let (mut m, id) = markt_mit(81);
        aendern(&mut m, &id, "annehmen", "ben", 1).unwrap();
        aendern(&mut m, &id, "melden", "ben", 2).unwrap();
        aendern(&mut m, &id, "ablehnen", "anna", 3).unwrap();
        assert_eq!(m.auftraege[0].ablehnungen, 1);
        aendern(&mut m, &id, "melden", "ben", 4).unwrap();
        let f = aendern(&mut m, &id, "ablehnen", "anna", 5).unwrap();
        assert!(m.auftraege.is_empty());
        assert_eq!(
            (f[0].an.as_str(), f[0].betrag, f[0].ansehen),
            ("ben", 41, 0)
        );
        assert_eq!(f[0].grund, format!("auftrag_geteilt:{id}"));
        assert_eq!((f[1].an.as_str(), f[1].betrag), ("anna", 40));
        assert_eq!(f[1].grund, format!("treuhand_teil:{id}"));
        assert_eq!(f[0].betrag + f[1].betrag, 81);
        assert_eq!(nach_gebuehr(41), 41);
        assert_eq!((nach_gebuehr(50), nach_gebuehr(100_000)), (49, 98_000));
        // One credit: all to the contractor, the client only gets a note.
        let (mut m, id) = markt_mit(1);
        aendern(&mut m, &id, "annehmen", "ben", 1).unwrap();
        for t in 0..MAX_ABLEHNUNGEN as i64 {
            aendern(&mut m, &id, "melden", "ben", 2 + t).unwrap();
            aendern(&mut m, &id, "ablehnen", "anna", 2 + t).unwrap();
        }
        assert!(m.auftraege.is_empty());
    }

    #[test]
    fn a_new_contractor_starts_without_rejections() {
        let (mut m, id) = markt_mit(10);
        aendern(&mut m, &id, "annehmen", "ben", 1).unwrap();
        aendern(&mut m, &id, "melden", "ben", 2).unwrap();
        aendern(&mut m, &id, "ablehnen", "anna", 3).unwrap();
        aendern(&mut m, &id, "zurueckgeben", "ben", 4).unwrap();
        assert_eq!(m.auftraege[0].ablehnungen, 0);
        let v = serde_json::to_value(&m).unwrap();
        assert!(v["auftraege"][0].get("ablehnungen").is_none());
    }

    #[test]
    fn withdrawing_refunds_only_when_allowed() {
        let (mut m, id) = markt_mit(50);
        assert!(aendern(&mut m, &id, "zurueckziehen", "ben", 1).is_err());
        aendern(&mut m, &id, "annehmen", "ben", 1).unwrap();
        assert!(aendern(&mut m, &id, "zurueckziehen", "anna", 2).is_err());
        let bis = m.auftraege[0].bis;
        let f = aendern(&mut m, &id, "zurueckziehen", "anna", bis).unwrap();
        assert_eq!((f[0].an.as_str(), f[0].betrag), ("anna", 50));
        assert_eq!(f[1].an, "ben");
        let (mut m, id) = markt_mit(50);
        let f = aendern(&mut m, &id, "zurueckziehen", "anna", 1).unwrap();
        assert_eq!(f.len(), 1);
    }

    #[test]
    fn giving_back_reopens() {
        let (mut m, id) = markt_mit(50);
        aendern(&mut m, &id, "annehmen", "ben", 1).unwrap();
        aendern(&mut m, &id, "zurueckgeben", "ben", 2).unwrap();
        assert_eq!(
            (m.auftraege[0].status, m.auftraege[0].nehmer.as_str()),
            (Status::Offen, "")
        );
    }

    #[test]
    fn deadlines_refund_or_pay() {
        let (mut m, id) = markt_mit(40);
        assert!(aufraeumen(&mut m, 100).is_empty());
        let f = aufraeumen(&mut m, 100 + 2 * TAG);
        assert_eq!((f[0].an.as_str(), f[0].betrag), ("anna", 40));
        let (mut m, id2) = markt_mit(40);
        assert_ne!(id, "");
        aendern(&mut m, &id2, "annehmen", "ben", 1).unwrap();
        aendern(&mut m, &id2, "melden", "ben", 1000).unwrap();
        assert!(aufraeumen(&mut m, 1000 + BESTAETIGEN_FRIST - 1).is_empty());
        let f = aufraeumen(&mut m, 1000 + BESTAETIGEN_FRIST);
        assert_eq!(
            (f[0].an.as_str(), f[0].betrag, f[0].ansehen),
            ("ben", 40, 1)
        );
        assert!(m.auftraege.is_empty());
    }

    #[test]
    fn taking_is_limited_and_views_hide_others_running_orders() {
        let mut m = Markt::default();
        for i in 0..4 {
            let von = format!("p{i}");
            einstellen(&mut m, &von, "Holz", "", "besorgen", 5, 1, 9, 0).unwrap();
        }
        for i in 0..MAX_ANGENOMMEN {
            aendern(&mut m, &format!("a{}", i + 1), "annehmen", "ben", 1).unwrap();
        }
        assert!(aendern(&mut m, "a4", "annehmen", "ben", 1).is_err());
        assert_eq!(sicht(&m, "cem").len(), 1);
        assert_eq!(sicht(&m, "ben").len(), 4);
        assert_eq!(sicht(&m, "p0")[1].id, "a1");
    }

    #[test]
    fn reading_drops_broken_entries() {
        let (m, _) = markt_mit(40);
        let v = serde_json::to_value(&m).unwrap();
        assert_eq!(lesen(&v), m);
        let kaputt = json!({"naechste": 3, "auftraege": [
            1,
            {"id": "a1", "von": "x", "titel": "t", "text": "", "art": "bauen", "lohn": 5,
             "status": "angenommen", "erstellt": 0, "bis": 9},
            {"id": "a2", "von": "x", "titel": "t", "text": "", "art": "bauen", "lohn": 5,
             "status": "offen", "erstellt": 0, "bis": 9}
        ]});
        let m = lesen(&kaputt);
        assert_eq!(m.auftraege.len(), 1);
        assert_eq!(m.naechste, 3);
        // Godot writes whole numbers as floats.
        let godot = json!({"naechste": 2.0, "auftraege": [{"id": "a1", "von": "x", "titel": "t",
            "text": "", "art": "bauen", "lohn": 5.0, "status": "offen", "erstellt": 0.0,
            "bis": 9.0, "gemeldet": 0.0}]});
        assert_eq!(lesen(&godot).auftraege.len(), 1);
    }
}
