//! Jobs as data (`jobs.json`) and shifts with start and end time.
//!
//! Nothing ticks: a shift is settled when someone looks at the player.

use std::sync::LazyLock;

use serde::{Deserialize, Serialize};

use super::kontakte::{self, Art};
use super::{Fehler, Leben};

#[derive(Debug, Deserialize, Serialize)]
pub struct JobDef {
    pub id: String,
    pub name: String,
    /// Length of a shift in seconds.
    pub dauer: i64,
    /// Pay for a full shift in CR.
    pub lohn: i64,
    #[serde(default)]
    pub ruf_ansehen: i64,
    #[serde(default)]
    pub ruf_strasse: i64,
    #[serde(default)]
    pub min_ansehen: i64,
    /// Employer who becomes a contact after a full shift.
    #[serde(default)]
    pub kontakt: String,
    /// Mini-game that can be played during the shift (`minispiel.rs`), "" for none.
    #[serde(default)]
    pub minispiel: String,
}

/// The running shift.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Schicht {
    pub job: String,
    pub name: String,
    pub start: i64,
    pub ende: i64,
    /// Mini-game rounds played in this shift.
    pub runden: i64,
}

/// A settled shift; the caller books `lohn` into the wallet.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Abrechnung {
    pub job: String,
    pub lohn: i64,
    pub voll: bool,
}

pub static JOBS: LazyLock<Vec<JobDef>> = LazyLock::new(|| {
    serde_json::from_str(include_str!("jobs.json")).expect("jobs.json is checked by the tests")
});

pub fn job(id: &str) -> Option<&'static JobDef> {
    JOBS.iter().find(|j| j.id == id)
}

/// Starts a shift. Settle first, otherwise a finished shift still counts as running.
pub fn schicht_starten(leben: &mut Leben, id: &str, jetzt: i64) -> Result<(), Fehler> {
    if leben.schicht.is_some() {
        return Err(Fehler::SchichtLaeuft);
    }
    let def = job(id).ok_or(Fehler::JobUnbekannt)?;
    if leben.ruf.ansehen < def.min_ansehen {
        return Err(Fehler::AnsehenZuNiedrig);
    }
    leben.schicht = Some(Schicht {
        job: def.id.clone(),
        name: def.name.clone(),
        start: jetzt,
        ende: jetzt.saturating_add(def.dauer),
        runden: 0,
    });
    Ok(())
}

/// Pays the shift if its end has passed. A job that no longer exists is dropped unpaid.
/// Rest bonus: `prozent` more pay for shifts settled before `bis` (Unix seconds).
#[derive(Clone, Copy, Debug, PartialEq, serde::Serialize)]
pub struct Erholung {
    pub bis: i64,
    pub prozent: i64,
}

/// Stored rest bonus, sanitized.
pub fn erholung_lesen(v: Option<&serde_json::Value>) -> Option<Erholung> {
    let v = v?;
    let num = |k: &str| {
        v.get(k)
            .and_then(|x| x.as_i64().or_else(|| x.as_f64().map(|f| f as i64)))
    };
    Some(Erholung {
        bis: num("bis")?,
        prozent: num("prozent")?.clamp(0, 50),
    })
}

/// Rests the player: `prozent` more pay for `dauer` seconds from `jetzt` (the better wins).
pub fn ausruhen(leben: &mut Leben, prozent: i64, dauer: i64, jetzt: i64) {
    let neu = Erholung {
        bis: jetzt + dauer.max(0),
        prozent: prozent.clamp(0, 50),
    };
    let alt_gilt = leben
        .erholung
        .is_some_and(|e| e.bis > jetzt && e.prozent > neu.prozent);
    if !alt_gilt {
        leben.erholung = Some(neu);
    }
}

fn mit_erholung(leben: &Leben, lohn: i64, jetzt: i64) -> i64 {
    match leben.erholung {
        Some(e) if jetzt <= e.bis => lohn + lohn * e.prozent / 100,
        _ => lohn,
    }
}

pub fn abrechnen(leben: &mut Leben, jetzt: i64) -> Option<Abrechnung> {
    let schicht = leben.schicht.as_ref()?;
    let Some(def) = job(&schicht.job) else {
        leben.schicht = None;
        return None;
    };
    if jetzt < schicht.ende {
        return None;
    }
    leben.schicht = None;
    leben.ruf.aendern(def.ruf_ansehen, def.ruf_strasse);
    if !def.kontakt.is_empty() {
        // A full or already filled list is fine here.
        let _ = kontakte::hinzufuegen(leben, &def.kontakt, Art::Npc, jetzt);
    }
    Some(Abrechnung {
        job: def.id.clone(),
        lohn: mit_erholung(leben, def.lohn, jetzt),
        voll: true,
    })
}

/// Ends the shift on request: in full if it is over, otherwise pro rata without reputation.
pub fn schicht_beenden(leben: &mut Leben, jetzt: i64) -> Result<Abrechnung, Fehler> {
    if let Some(done) = abrechnen(leben, jetzt) {
        return Ok(done);
    }
    let schicht = leben.schicht.take().ok_or(Fehler::KeineSchicht)?;
    let def = job(&schicht.job).ok_or(Fehler::JobUnbekannt)?;
    let length = (schicht.ende - schicht.start).max(1);
    let worked = jetzt.saturating_sub(schicht.start).clamp(0, length);
    Ok(Abrechnung {
        job: schicht.job,
        lohn: mit_erholung(leben, def.lohn * worked / length, jetzt),
        voll: false,
    })
}

#[cfg(test)]
mod tests {
    #[test]
    fn rested_players_earn_more_until_it_wears_off() {
        let mut leben = Leben::neu(0);
        ausruhen(&mut leben, 20, 100, 0);
        assert_eq!(mit_erholung(&leben, 50, 50), 60);
        assert_eq!(mit_erholung(&leben, 50, 101), 50);
        ausruhen(&mut leben, 5, 1000, 10);
        assert_eq!(leben.erholung.unwrap().prozent, 20, "the better one stays");
        let back = erholung_lesen(Some(&serde_json::json!(leben.erholung)));
        assert_eq!(back, leben.erholung);
    }

    use super::*;

    fn working() -> Leben {
        let mut leben = Leben::neu(0);
        schicht_starten(&mut leben, "pommesbude", 1000).unwrap();
        leben
    }

    #[test]
    fn data_is_usable() {
        for def in JOBS.iter() {
            assert!(def.dauer > 0 && def.lohn >= 0, "{}", def.id);
            assert!(kontakte::npc(&def.kontakt).is_some(), "{}", def.id);
        }
        assert!(job("pommesbude").is_some() && job("strasse_kehren").is_some());
    }

    #[test]
    fn a_shift_stores_start_and_end() {
        let leben = working();
        let schicht = leben.schicht.unwrap();
        assert_eq!((schicht.start, schicht.ende), (1000, 1480));
    }

    #[test]
    fn nothing_is_paid_before_the_end() {
        let mut leben = working();
        assert_eq!(abrechnen(&mut leben, 1479), None);
        assert!(leben.schicht.is_some());
    }

    #[test]
    fn offline_time_is_settled_exactly_once() {
        let mut leben = working();
        let done = abrechnen(&mut leben, 1000 + 7 * 86_400).unwrap();
        assert_eq!((done.lohn, done.voll), (48, true));
        assert_eq!(leben.ruf.ansehen, 21);
        assert!(leben.kontakte.iter().any(|k| k.id == "npc:imbiss_chefin"));
        assert_eq!(abrechnen(&mut leben, 2_000_000), None);
        assert_eq!(leben.ruf.ansehen, 21);
    }

    #[test]
    fn ending_early_pays_pro_rata_without_reputation() {
        let mut leben = working();
        let done = schicht_beenden(&mut leben, 1120).unwrap();
        assert_eq!((done.lohn, done.voll), (12, false));
        assert_eq!(leben.ruf.ansehen, 20);
        assert_eq!(schicht_beenden(&mut leben, 1200), Err(Fehler::KeineSchicht));
    }

    #[test]
    fn a_clock_going_backwards_pays_nothing() {
        let mut leben = working();
        assert_eq!(schicht_beenden(&mut leben, 0).unwrap().lohn, 0);
    }

    #[test]
    fn only_one_shift_and_only_known_jobs() {
        let mut leben = working();
        assert_eq!(
            schicht_starten(&mut leben, "strasse_kehren", 1001),
            Err(Fehler::SchichtLaeuft)
        );
        leben.schicht = None;
        assert_eq!(
            schicht_starten(&mut leben, "astronaut", 1001),
            Err(Fehler::JobUnbekannt)
        );
    }

    #[test]
    fn standing_gains_stop_at_the_limit() {
        let mut leben = working();
        leben.ruf.ansehen = 100;
        abrechnen(&mut leben, 5000).unwrap();
        assert_eq!(leben.ruf.ansehen, 100);
    }
}
