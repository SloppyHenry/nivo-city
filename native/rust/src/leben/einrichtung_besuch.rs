//! Visits: who may come into a home (`recht`: only the owner, contacts, everyone), ringing
//! at the door, the owner opening or inviting (a pass for a while), and visitors rating the
//! home (1–5 stars, one rating per visitor, changeable). Visitors are ids; a later NPC visitor
//! (`npc:<id>`) passes the same rules.

use std::collections::BTreeMap;

use super::einrichtung::WohnungStand;

pub const NUR_ICH: &str = "nur_ich";
pub const KONTAKTE: &str = "kontakte";
pub const ALLE: &str = "alle";
/// Seconds a door opened or an invitation lets the visitor in.
pub const EINLASS: i64 = 1800;
/// Seconds a ring waits for the owner.
pub const KLINGEL: i64 = 300;
const MAX_EINTRAEGE: usize = 32;

/// What ringing did.
#[derive(Clone, Debug, PartialEq)]
pub enum Klingel {
    /// The visitor may come in now.
    Herein,
    /// The owner was told; the visitor waits.
    Wartet,
}

/// The stored right, sanitized (`""` reads as [`KONTAKTE`]).
pub fn recht(raw: &str) -> &'static str {
    match raw {
        NUR_ICH => NUR_ICH,
        ALLE => ALLE,
        _ => KONTAKTE,
    }
}

/// Whether `besucher` may come into `stand` (of `besitzer`) at `jetzt`. `kontakt`: the
/// visitor is in the owner's contacts.
pub fn darf_rein(
    stand: &WohnungStand,
    besitzer: &str,
    besucher: &str,
    kontakt: bool,
    jetzt: i64,
) -> bool {
    if besucher == besitzer {
        return true;
    }
    if stand.einlass.get(besucher).is_some_and(|&bis| jetzt < bis) {
        return true;
    }
    match recht(&stand.besuch) {
        ALLE => true,
        KONTAKTE => kontakt,
        _ => false,
    }
}

/// `besucher` rings at `jetzt`: in at once when allowed, else the owner gets a ring.
pub fn klingeln(
    stand: &mut WohnungStand,
    besitzer: &str,
    besucher: &str,
    kontakt: bool,
    jetzt: i64,
) -> Klingel {
    if darf_rein(stand, besitzer, besucher, kontakt, jetzt) {
        return Klingel::Herein;
    }
    aufraeumen(stand, jetzt);
    if stand.klingeln.len() < MAX_EINTRAEGE || stand.klingeln.contains_key(besucher) {
        stand.klingeln.insert(besucher.to_string(), jetzt + KLINGEL);
    }
    Klingel::Wartet
}

/// The owner lets `besucher` in (answering a ring or inviting): a pass until `jetzt + EINLASS`.
pub fn einlassen(stand: &mut WohnungStand, besucher: &str, jetzt: i64) -> Result<(), &'static str> {
    if besucher.is_empty() || besucher.len() > 40 {
        return Err("Unbekannter Besuch");
    }
    aufraeumen(stand, jetzt);
    if stand.einlass.len() >= MAX_EINTRAEGE && !stand.einlass.contains_key(besucher) {
        return Err("Zu viele Einladungen offen");
    }
    stand.klingeln.remove(besucher);
    stand.einlass.insert(besucher.to_string(), jetzt + EINLASS);
    stand.rev += 1;
    Ok(())
}

/// Sets who may come in.
pub fn recht_setzen(stand: &mut WohnungStand, neu: &str) -> Result<(), &'static str> {
    if ![NUR_ICH, KONTAKTE, ALLE].contains(&neu) {
        return Err("Unbekanntes Besuchsrecht");
    }
    stand.besuch = neu.to_string();
    stand.rev += 1;
    Ok(())
}

/// `besucher` rates the home with `sterne` (1–5); the owner cannot. Returns whether it is
/// the visitor's first rating of this home.
pub fn bewerten(
    stand: &mut WohnungStand,
    besitzer: &str,
    besucher: &str,
    sterne: i64,
) -> Result<bool, &'static str> {
    if besucher == besitzer {
        return Err("Die eigene Wohnung bewertest du nicht");
    }
    if !(1..=5).contains(&sterne) {
        return Err("Bitte 1 bis 5 Sterne");
    }
    let neu = !stand.bewertungen.contains_key(besucher);
    if neu && stand.bewertungen.len() >= MAX_EINTRAEGE * 4 {
        return Err("Zu viele Bewertungen");
    }
    stand.bewertungen.insert(besucher.to_string(), sterne);
    stand.rev += 1;
    Ok(neu)
}

/// Rings still waiting at `jetzt`: visitor → until.
#[cfg(test)]
pub fn offene_klingeln(stand: &WohnungStand, jetzt: i64) -> BTreeMap<String, i64> {
    stand
        .klingeln
        .iter()
        .filter(|(_, bis)| jetzt < **bis)
        .map(|(k, v)| (k.clone(), *v))
        .collect()
}

fn aufraeumen(stand: &mut WohnungStand, jetzt: i64) {
    stand.klingeln.retain(|_, bis| jetzt < *bis);
    stand.einlass.retain(|_, bis| jetzt < *bis);
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::leben::einrichtung::standard_stand;

    fn stand() -> WohnungStand {
        standard_stand("innen/wohnen/einzimmer")
    }

    #[test]
    fn rights_decide_who_comes_in() {
        let mut st = stand();
        assert!(darf_rein(&st, "o", "o", false, 0));
        assert!(darf_rein(&st, "o", "k", true, 0), "contacts by default");
        assert!(!darf_rein(&st, "o", "x", false, 0));
        recht_setzen(&mut st, ALLE).unwrap();
        assert!(darf_rein(&st, "o", "x", false, 0));
        recht_setzen(&mut st, NUR_ICH).unwrap();
        assert!(!darf_rein(&st, "o", "k", true, 0));
        assert!(recht_setzen(&mut st, "wer").is_err());
    }

    #[test]
    fn a_ring_waits_until_the_owner_opens_and_the_pass_runs_out() {
        let mut st = stand();
        assert_eq!(klingeln(&mut st, "o", "x", false, 10), Klingel::Wartet);
        assert!(offene_klingeln(&st, 20).contains_key("x"));
        assert!(offene_klingeln(&st, 10 + KLINGEL).is_empty());
        einlassen(&mut st, "x", 30).unwrap();
        assert!(st.klingeln.is_empty());
        assert_eq!(klingeln(&mut st, "o", "x", false, 40), Klingel::Herein);
        assert!(!darf_rein(&st, "o", "x", false, 30 + EINLASS));
    }

    #[test]
    fn visitors_rate_once_and_may_change_it() {
        let mut st = stand();
        assert!(bewerten(&mut st, "o", "o", 5).is_err());
        assert!(bewerten(&mut st, "o", "x", 6).is_err());
        assert_eq!(bewerten(&mut st, "o", "x", 4), Ok(true));
        assert_eq!(bewerten(&mut st, "o", "x", 2), Ok(false));
        assert_eq!(st.bewertungen["x"], 2);
        assert!(
            bewerten(&mut st, "o", "npc:lena", 5).is_ok(),
            "NPC visitors later"
        );
    }
}
