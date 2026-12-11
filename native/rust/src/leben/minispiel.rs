//! Mini-games during a shift. The first one is `theke` (counter, GAME_CONCEPT section 4): the
//! server draws a few orders from a seed, the client sends what it served, Rust counts the hits.
//! Tips go to the wallet, a good round adds food to the inventory.

use serde::Serialize;
use serde_json::Value;

use super::inventar::{self, Posten};
use super::jobs::{self, Abrechnung};
use super::{Fehler, Leben};

pub const THEKE: &str = "theke";
pub const KEHREN: &str = "kehren";
/// What the counter sells, by key 1 to 4.
pub const MENUE: [&str; 4] = ["pommes", "currywurst", "cola", "mayo"];
pub const BESTELLUNGEN: usize = 4;
/// Most items in one order.
pub const MAX_TEILE: u64 = 3;
/// Seconds a round may take; later answers count as no hit.
pub const ZEIT: i64 = 60;
/// Rounds per shift.
pub const MAX_RUNDEN: i64 = 5;
/// Tip per correct order in CR.
pub const TRINKGELD: i64 = 4;
const SEED_MASKE: u64 = (1 << 52) - 1;

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Ergebnis {
    pub treffer: i64,
    pub trinkgeld: i64,
    pub gegenstaende: Vec<Posten>,
}

/// The current or last round; `ergebnis` is set once it is over.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Minispiel {
    pub spiel: String,
    pub start: i64,
    pub seed: u64,
    /// Indices into [`MENUE`], derived from `seed`.
    pub bestellungen: Vec<Vec<u8>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ergebnis: Option<Ergebnis>,
}

fn mischen(mut x: u64) -> u64 {
    x = x.wrapping_add(0x9e37_79b9_7f4a_7c15);
    x = (x ^ (x >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
    x = (x ^ (x >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
    x ^ (x >> 31)
}

/// The orders of a round with `seed`, each sorted.
pub fn bestellungen(seed: u64) -> Vec<Vec<u8>> {
    let mut x = seed;
    (0..BESTELLUNGEN)
        .map(|_| {
            x = mischen(x);
            let teile = 1 + x % MAX_TEILE;
            let mut b: Vec<u8> = (0..teile)
                .map(|i| ((x >> (8 + 8 * i)) % MENUE.len() as u64) as u8)
                .collect();
            b.sort_unstable();
            b
        })
        .collect()
}

/// Starts a round of `spiel`; needs a shift whose job offers it and rounds left.
pub fn starten(leben: &mut Leben, spiel: &str, jetzt: i64) -> Result<(), Fehler> {
    let schicht = leben.schicht.as_ref().ok_or(Fehler::KeineSchicht)?;
    let def = jobs::job(&schicht.job).ok_or(Fehler::JobUnbekannt)?;
    if def.minispiel.is_empty() || def.minispiel != spiel {
        return Err(Fehler::MinispielFalsch);
    }
    if schicht.runden >= MAX_RUNDEN {
        return Err(Fehler::RundenVorbei);
    }
    let roh = (schicht.start as u64) ^ ((schicht.runden as u64) << 40) ^ jetzt as u64;
    // Godot keeps numbers as doubles: the seed must fit 52 bits to survive a save.
    let seed = mischen(roh) & SEED_MASKE;
    leben.minispiel = Some(Minispiel {
        spiel: spiel.to_string(),
        start: jetzt,
        seed,
        bestellungen: bestellungen(seed),
        ergebnis: None,
    });
    Ok(())
}

/// The served orders from the client: a list of lists of menu indices, sorted here.
fn antworten(v: &Value) -> Vec<Vec<u8>> {
    let liste = v.as_array().map_or(&[][..], Vec::as_slice);
    liste
        .iter()
        .take(BESTELLUNGEN)
        .map(|b| {
            let teile = b.as_array().map_or(&[][..], Vec::as_slice);
            let mut out: Vec<u8> = teile
                .iter()
                .take(8)
                .filter_map(Value::as_f64)
                .filter(|f| *f >= 0.0 && *f < MENUE.len() as f64)
                .map(|f| f as u8)
                .collect();
            out.sort_unstable();
            out
        })
        .collect()
}

/// Loot for a good round: food at the counter, deposit bottles when sweeping.
fn beute(spiel: &str, treffer: i64) -> Vec<Posten> {
    let mut out = Vec::new();
    if spiel == KEHREN {
        if treffer >= BESTELLUNGEN as i64 {
            out.push(Posten {
                id: "pfandflasche".into(),
                anzahl: 2,
            });
        } else if treffer >= 2 {
            out.push(Posten {
                id: "pfandflasche".into(),
                anzahl: 1,
            });
        }
        return out;
    }
    if treffer >= 3 {
        out.push(Posten {
            id: "pommes".into(),
            anzahl: 1,
        });
    }
    if treffer >= BESTELLUNGEN as i64 {
        out.push(Posten {
            id: "currywurst".into(),
            anzahl: 1,
        });
    }
    out
}

/// Ends the running round; the caller books the tip. Food that does not fit is left out.
pub fn beenden(leben: &mut Leben, served: &Value, jetzt: i64) -> Result<Abrechnung, Fehler> {
    let laeuft = leben.minispiel.as_ref().filter(|m| m.ergebnis.is_none());
    let spiel = laeuft.ok_or(Fehler::KeinMinispiel)?.clone();
    let schicht = leben.schicht.as_mut().ok_or(Fehler::KeineSchicht)?;
    schicht.runden += 1;
    let job = schicht.job.clone();
    let rechtzeitig = (0..=ZEIT).contains(&(jetzt - spiel.start));
    let treffer = if rechtzeitig {
        let served = antworten(served);
        spiel
            .bestellungen
            .iter()
            .zip(&served)
            .filter(|(a, b)| a == b)
            .count() as i64
    } else {
        0
    };
    let mut gegenstaende = beute(&spiel.spiel, treffer);
    if inventar::erhalten(leben, &gegenstaende).is_err() {
        gegenstaende.clear();
    }
    let trinkgeld = treffer * TRINKGELD;
    let ergebnis = Ergebnis {
        treffer,
        trinkgeld,
        gegenstaende,
    };
    leben.minispiel = Some(Minispiel {
        ergebnis: Some(ergebnis),
        ..spiel
    });
    Ok(Abrechnung {
        job,
        lohn: trinkgeld,
        voll: false,
    })
}

/// Reads a stored round; the orders are drawn again from the seed.
pub fn lesen(v: &Value) -> Option<Minispiel> {
    let m = v.get("minispiel")?;
    let spiel = m.get("spiel")?.as_str()?;
    if spiel != THEKE && spiel != KEHREN {
        return None;
    }
    let seed = m.get("seed")?.as_f64().filter(|f| *f >= 0.0)? as u64 & SEED_MASKE;
    let ergebnis = m.get("ergebnis").map(|e| Ergebnis {
        treffer: e.get("treffer").and_then(Value::as_f64).unwrap_or(0.0) as i64,
        trinkgeld: e.get("trinkgeld").and_then(Value::as_f64).unwrap_or(0.0) as i64,
        gegenstaende: e
            .get("gegenstaende")
            .map_or_else(Vec::new, inventar::posten),
    });
    Some(Minispiel {
        spiel: spiel.to_string(),
        start: m.get("start").and_then(Value::as_f64).unwrap_or(0.0) as i64,
        seed,
        bestellungen: bestellungen(seed),
        ergebnis,
    })
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    fn at_the_counter() -> Leben {
        let mut leben = Leben::neu(0);
        jobs::schicht_starten(&mut leben, "pommesbude", 1000).unwrap();
        leben
    }

    fn served(m: &Minispiel) -> Value {
        json!(
            m.bestellungen
                .iter()
                .map(|b| b.iter().rev().map(|i| f64::from(*i)).collect::<Vec<_>>())
                .collect::<Vec<_>>()
        )
    }

    #[test]
    fn orders_are_fixed_by_the_seed() {
        assert_eq!(bestellungen(42), bestellungen(42));
        assert_ne!(bestellungen(42), bestellungen(43));
        for b in bestellungen(7) {
            assert!(!b.is_empty() && b.len() as u64 <= MAX_TEILE);
            assert!(b.iter().all(|i| usize::from(*i) < MENUE.len()));
        }
    }

    #[test]
    fn a_perfect_round_pays_tips_and_food() {
        let mut leben = at_the_counter();
        starten(&mut leben, THEKE, 1010).unwrap();
        let antwort = served(leben.minispiel.as_ref().unwrap());
        let done = beenden(&mut leben, &antwort, 1030).unwrap();
        assert_eq!((done.lohn, done.job.as_str()), (16, "pommesbude"));
        assert_eq!(inventar::anzahl(&leben, "pommes"), 1);
        assert_eq!(inventar::anzahl(&leben, "currywurst"), 1);
        assert_eq!(leben.schicht.as_ref().unwrap().runden, 1);
        assert_eq!(
            beenden(&mut leben, &antwort, 1031),
            Err(Fehler::KeinMinispiel)
        );
    }

    #[test]
    fn wrong_or_late_answers_score_nothing() {
        let mut leben = at_the_counter();
        starten(&mut leben, THEKE, 1010).unwrap();
        assert_eq!(
            beenden(&mut leben, &json!("quatsch"), 1020).unwrap().lohn,
            0
        );
        starten(&mut leben, THEKE, 1100).unwrap();
        let antwort = served(leben.minispiel.as_ref().unwrap());
        assert_eq!(
            beenden(&mut leben, &antwort, 1100 + ZEIT + 1).unwrap().lohn,
            0
        );
        assert!(leben.inventar.is_empty());
    }

    #[test]
    fn only_during_the_right_shift_and_limited_rounds() {
        let mut leben = Leben::neu(0);
        assert_eq!(starten(&mut leben, THEKE, 0), Err(Fehler::KeineSchicht));
        jobs::schicht_starten(&mut leben, "strasse_kehren", 0).unwrap();
        assert_eq!(starten(&mut leben, THEKE, 0), Err(Fehler::MinispielFalsch));
        let mut leben = at_the_counter();
        for t in 0..MAX_RUNDEN {
            starten(&mut leben, THEKE, 1000 + t).unwrap();
            beenden(&mut leben, &json!([]), 1000 + t).unwrap();
        }
        assert_eq!(starten(&mut leben, THEKE, 2000), Err(Fehler::RundenVorbei));
    }

    #[test]
    fn sweeping_round_pays_tips_and_bottles() {
        let mut leben = Leben::neu(0);
        jobs::schicht_starten(&mut leben, "strasse_kehren", 1000).unwrap();
        starten(&mut leben, KEHREN, 1010).unwrap();
        let antwort = served(leben.minispiel.as_ref().unwrap());
        let done = beenden(&mut leben, &antwort, 1025).unwrap();
        assert_eq!((done.lohn, done.job.as_str()), (16, "strasse_kehren"));
        assert_eq!(inventar::anzahl(&leben, "pfandflasche"), 2);
    }

    #[test]
    fn a_round_survives_a_save_as_doubles() {
        let mut leben = at_the_counter();
        starten(&mut leben, THEKE, 1010).unwrap();
        let mut raw = serde_json::to_value(&leben).unwrap();
        let seed = raw["minispiel"]["seed"].as_u64().unwrap();
        raw["minispiel"]["seed"] = json!(seed as f64);
        assert_eq!(lesen(&raw), leben.minispiel);
        let antwort = served(leben.minispiel.as_ref().unwrap());
        beenden(&mut leben, &antwort, 1020).unwrap();
        let mut raw = serde_json::to_value(&leben).unwrap();
        raw["minispiel"]["ergebnis"]["gegenstaende"][0]["anzahl"] = json!(1.0);
        raw["minispiel"]["seed"] = json!(raw["minispiel"]["seed"].as_u64().unwrap() as f64);
        assert_eq!(lesen(&raw), leben.minispiel);
    }
}
