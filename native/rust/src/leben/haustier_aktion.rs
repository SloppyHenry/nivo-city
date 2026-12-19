//! What a player does with pets: adopt, rename, give away, take along, leave at home, pet and
//! feed. Every function settles the needs first and changes all or nothing; refusals are the
//! text shown to the player. The caller books the returned fee (`adoptieren`) into the wallet.

use super::Leben;
use super::haustier::{self, Haustier, MAX_TIERE, Mitnahme, Ort, Tiere, VOLL};
use super::inventar::{self, Posten};

/// Item ids (`gegenstaende.json`).
pub const FUTTER: &str = "tierfutter";
pub const LECKERLI: &str = "leckerli";
pub const LEINE: &str = "leine";
/// What food does: (hunger less, affection more).
const FUTTER_WIRKUNG: (f64, f64) = (60.0, 5.0);
const LECKERLI_WIRKUNG: (f64, f64) = (15.0, 15.0);
/// Affection gained by petting.
const STREICHELN: f64 = 20.0;
/// Below this hunger a pet refuses a full meal (treats always go down).
const SATT_UNTER: f64 = 10.0;
/// Food that comes with an adoption, as far as the inventory has room.
const START_FUTTER: i64 = 2;

pub const UNBEKANNT: &str = "Dieses Tier gibt es nicht";
pub const ART_UNBEKANNT: &str = "Diese Tierart gibt es hier nicht";
pub const VOLL_TEXT: &str = "Mehr Tiere kannst du nicht halten";
pub const NAME_TEXT: &str = "Name: 1 bis 16 Buchstaben, Ziffern, Leerzeichen oder -";
pub const FELL_TEXT: &str = "Diese Fellfarbe gibt es nicht";
pub const LEINE_TEXT: &str = "Dafür brauchst du eine Leine";
pub const SATT_TEXT: &str = "Dein Tier ist gerade satt";
pub const FUTTER_TEXT: &str = "Das frisst dein Tier nicht";
pub const SCHON_DABEI: &str = "Dein Tier ist schon bei dir";
pub const SCHON_DAHEIM: &str = "Dein Tier ist schon zu Hause";

fn tier<'a>(tiere: &'a mut Tiere, id: &str, jetzt: i64) -> Result<&'a mut Haustier, &'static str> {
    let t = tiere.finden(id).ok_or(UNBEKANNT)?;
    haustier::abrechnen(t, jetzt);
    Ok(t)
}

/// Adopts a pet of kind `art`; returns the fee. A leash comes along for leash kinds if the
/// player has none, and some food, both only as far as the inventory has room.
pub fn adoptieren(
    tiere: &mut Tiere,
    leben: &mut Leben,
    art: &str,
    name: &str,
    fell: usize,
    jetzt: i64,
) -> Result<i64, &'static str> {
    let def = haustier::art(art).ok_or(ART_UNBEKANNT)?;
    if tiere.liste.len() >= MAX_TIERE {
        return Err(VOLL_TEXT);
    }
    if !haustier::name_ok(name) {
        return Err(NAME_TEXT);
    }
    if fell >= def.felle.len() {
        return Err(FELL_TEXT);
    }
    tiere.naechste += 1;
    let id = format!("t{}", tiere.naechste);
    tiere
        .liste
        .push(Haustier::neu(id, def, name.to_string(), fell, jetzt));
    if def.mitnahme == Mitnahme::Leine && inventar::anzahl(leben, LEINE) == 0 {
        let _ = inventar::erhalten(leben, &[posten(LEINE, 1)]);
    }
    let _ = inventar::erhalten(leben, &[posten(FUTTER, START_FUTTER)]);
    Ok(def.preis)
}

fn posten(id: &str, anzahl: i64) -> Posten {
    Posten {
        id: id.to_string(),
        anzahl,
    }
}

pub fn umbenennen(tiere: &mut Tiere, id: &str, name: &str, jetzt: i64) -> Result<(), &'static str> {
    if !haustier::name_ok(name) {
        return Err(NAME_TEXT);
    }
    tier(tiere, id, jetzt)?.name = name.to_string();
    Ok(())
}

/// Gives a pet to the shelter; no refund.
pub fn abgeben(tiere: &mut Tiere, id: &str) -> Result<(), &'static str> {
    let vorher = tiere.liste.len();
    tiere.liste.retain(|t| t.id != id);
    if tiere.liste.len() == vorher {
        return Err(UNBEKANNT);
    }
    Ok(())
}

/// Takes a pet along; a pet that was along goes home. Leash kinds need a leash.
pub fn mitnehmen(
    tiere: &mut Tiere,
    leben: &Leben,
    id: &str,
    jetzt: i64,
) -> Result<(), &'static str> {
    haustier::alle_abrechnen(tiere, jetzt);
    let t = tier(tiere, id, jetzt)?;
    if t.ort == Ort::Dabei {
        return Err(SCHON_DABEI);
    }
    if t.def().mitnahme == Mitnahme::Leine && inventar::anzahl(leben, LEINE) == 0 {
        return Err(LEINE_TEXT);
    }
    for other in &mut tiere.liste {
        other.ort = if other.id == id {
            Ort::Dabei
        } else {
            Ort::Daheim
        };
    }
    Ok(())
}

pub fn dalassen(tiere: &mut Tiere, id: &str, jetzt: i64) -> Result<(), &'static str> {
    let t = tier(tiere, id, jetzt)?;
    if t.ort == Ort::Daheim {
        return Err(SCHON_DAHEIM);
    }
    t.ort = Ort::Daheim;
    Ok(())
}

pub fn streicheln(tiere: &mut Tiere, id: &str, jetzt: i64) -> Result<(), &'static str> {
    let t = tier(tiere, id, jetzt)?;
    t.zuneigung = (t.zuneigung + STREICHELN).min(VOLL);
    Ok(())
}

/// Feeds one piece of `gegenstand` from the inventory.
pub fn fuettern(
    tiere: &mut Tiere,
    leben: &mut Leben,
    id: &str,
    gegenstand: &str,
    jetzt: i64,
) -> Result<(), &'static str> {
    let (satt, lieb) = match gegenstand {
        FUTTER => FUTTER_WIRKUNG,
        LECKERLI => LECKERLI_WIRKUNG,
        _ => return Err(FUTTER_TEXT),
    };
    let t = tier(tiere, id, jetzt)?;
    if gegenstand == FUTTER && t.hunger < SATT_UNTER {
        return Err(SATT_TEXT);
    }
    inventar::abgeben(leben, &[posten(gegenstand, 1)]).map_err(|f| f.text())?;
    t.hunger = (t.hunger - satt).max(0.0);
    t.zuneigung = (t.zuneigung + lieb).min(VOLL);
    Ok(())
}
