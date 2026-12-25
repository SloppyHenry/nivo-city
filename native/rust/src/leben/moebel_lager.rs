//! A player's furniture storage: bought pieces that stand in no apartment yet.
//!
//! The storage belongs to the player, not to an apartment (`Wohnungen::lager[spieler]`), and
//! has no slots like the pocket inventory (`inventar.rs`): furniture is no pocket content.
//! Entries are part id, colour and count; a missing storage reads as empty.
//!
//! The limits hold for what the player puts in. When the game itself clears out a home, all of it
//! goes in ([`einlagern_vom_umzug`]); a storage beyond the limits only gets emptier.

use serde::Serialize;
use serde_json::Value;

use super::moebel_katalog as kat;

/// Most different entries (part and colour) per player.
pub const MAX_POSTEN: usize = 300;
/// Most pieces of one entry.
pub const MAX_ANZAHL: i64 = 99;
/// A higher count in a save is damaged.
const MAX_GELESEN: i64 = 100_000;

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct LagerPosten {
    pub teil: String,
    pub farbe: String,
    pub anzahl: i64,
}

pub type Lager = Vec<LagerPosten>;

/// Pieces of `teil` in any colour.
pub fn bestand(lager: &Lager, teil: &str) -> i64 {
    lager
        .iter()
        .filter(|p| p.teil == teil)
        .map(|p| p.anzahl)
        .sum()
}

/// Whether `n` more pieces of `teil` in `farbe` still fit.
pub fn passt(lager: &Lager, teil: &str, farbe: &str, n: i64) -> bool {
    match lager.iter().find(|p| p.teil == teil && p.farbe == farbe) {
        Some(p) => p.anzahl + n <= MAX_ANZAHL,
        None => n <= MAX_ANZAHL && lager.len() < MAX_POSTEN,
    }
}

/// Puts `n` pieces in; false (and nothing changed) when they do not fit.
pub fn legen(lager: &mut Lager, teil: &str, farbe: &str, n: i64) -> bool {
    if n < 1 || !passt(lager, teil, farbe, n) {
        return false;
    }
    match lager
        .iter_mut()
        .find(|p| p.teil == teil && p.farbe == farbe)
    {
        Some(p) => p.anzahl += n,
        None => lager.push(LagerPosten {
            teil: teil.to_string(),
            farbe: farbe.to_string(),
            anzahl: n,
        }),
    }
    true
}

/// Puts `n` pieces in whatever the limits say: the furniture of a home the game clears out (new
/// rooms, a house that is gone) goes into the storage completely, never into money. So do the
/// rewards of furnishing goals.
pub fn einlagern_vom_umzug(lager: &mut Lager, teil: &str, farbe: &str, n: i64) {
    if n < 1 {
        return;
    }
    match lager
        .iter_mut()
        .find(|p| p.teil == teil && p.farbe == farbe)
    {
        Some(p) => p.anzahl = p.anzahl.saturating_add(n),
        None => lager.push(LagerPosten {
            teil: teil.to_string(),
            farbe: farbe.to_string(),
            anzahl: n,
        }),
    }
}

/// Takes one piece of `teil`, preferably in `farbe`; returns the colour it had.
pub fn nehmen(lager: &mut Lager, teil: &str, farbe: &str) -> Option<String> {
    let idx = lager
        .iter()
        .position(|p| p.teil == teil && p.farbe == farbe)
        .or_else(|| lager.iter().position(|p| p.teil == teil))?;
    abziehen(lager, idx, 1)
}

/// Takes `n` pieces of exactly `teil` in `farbe`; false (nothing changed) if too few.
pub fn nehmen_genau(lager: &mut Lager, teil: &str, farbe: &str, n: i64) -> bool {
    let Some(idx) = lager
        .iter()
        .position(|p| p.teil == teil && p.farbe == farbe)
    else {
        return false;
    };
    if n < 1 || lager[idx].anzahl < n {
        return false;
    }
    abziehen(lager, idx, n).is_some()
}

fn abziehen(lager: &mut Lager, idx: usize, n: i64) -> Option<String> {
    let farbe = lager[idx].farbe.clone();
    lager[idx].anzahl -= n;
    if lager[idx].anzahl <= 0 {
        lager.remove(idx);
    }
    Some(farbe)
}

/// Reads a stored storage; unknown parts, colours and broken entries are dropped. What lies beyond
/// the limits stays ([`einlagern_vom_umzug`]).
pub fn lesen(v: Option<&Value>) -> Lager {
    let mut out = Lager::new();
    for item in v.and_then(Value::as_array).into_iter().flatten() {
        let teil = item.get("teil").and_then(Value::as_str).unwrap_or("");
        if kat::moebel_by_id(teil).is_none() {
            continue;
        }
        let farbe = item.get("farbe").and_then(Value::as_str).unwrap_or("");
        let farbe = super::einrichtung::clean_farbe(Some(farbe));
        let n = super::einrichtung::as_i64(item.get("anzahl")).unwrap_or(0);
        einlagern_vom_umzug(&mut out, teil, &farbe, n.min(MAX_GELESEN));
    }
    out
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn put_in_take_out_and_count() {
        let mut l = Lager::new();
        assert!(legen(&mut l, "stuhl_billig", "standard", 2));
        assert!(legen(&mut l, "stuhl_billig", "cyan", 1));
        assert_eq!(bestand(&l, "stuhl_billig"), 3);
        assert_eq!(
            nehmen(&mut l, "stuhl_billig", "cyan").as_deref(),
            Some("cyan")
        );
        assert_eq!(
            nehmen(&mut l, "stuhl_billig", "cyan").as_deref(),
            Some("standard"),
            "another colour when the wished one is gone"
        );
        assert_eq!(l.len(), 1);
        assert!(!nehmen_genau(&mut l, "stuhl_billig", "standard", 2));
        assert!(nehmen_genau(&mut l, "stuhl_billig", "standard", 1));
        assert!(l.is_empty());
        assert_eq!(nehmen(&mut l, "stuhl_billig", "standard"), None);
    }

    /// Clearing out a home fills the storage beyond its limits; it stays so when read again, one
    /// takes out as always and puts in only below the limits.
    #[test]
    fn a_cleared_home_goes_in_beyond_the_limits() {
        let mut l = Lager::new();
        for i in 0..MAX_POSTEN {
            assert!(legen(&mut l, "stuhl_billig", &format!("#{i:06x}"), 1));
        }
        assert!(!legen(&mut l, "sofa_solide", "standard", 1));
        einlagern_vom_umzug(&mut l, "sofa_solide", "standard", MAX_ANZAHL + 1);
        einlagern_vom_umzug(&mut l, "sofa_solide", "standard", 0);
        assert_eq!(bestand(&l, "sofa_solide"), MAX_ANZAHL + 1);
        assert_eq!(l.len(), MAX_POSTEN + 1);
        assert_eq!(lesen(Some(&json!(l))), l, "reading takes nothing away");
        assert!(!legen(&mut l, "sofa_solide", "standard", 1));
        assert!(nehmen_genau(&mut l, "sofa_solide", "standard", 2));
        assert!(legen(&mut l, "sofa_solide", "standard", 1));
        assert!(!legen(&mut l, "sofa_solide", "standard", 1));
        assert!(!legen(&mut l, "stuhl_holz", "standard", 1), "no new kind");
    }

    #[test]
    fn limits_and_reading_drop_rubbish() {
        let mut l = Lager::new();
        assert!(legen(&mut l, "stuhl_billig", "standard", MAX_ANZAHL));
        assert!(!legen(&mut l, "stuhl_billig", "standard", 1));
        assert!(!legen(&mut l, "stuhl_billig", "cyan", 0));
        let raw = json!([
            {"teil": "stuhl_billig", "farbe": "standard", "anzahl": 2.0},
            {"teil": "raumschiff", "farbe": "standard", "anzahl": 1},
            {"teil": "stuhl_billig", "farbe": "standard", "anzahl": 1},
            {"teil": "sofa_solide", "anzahl": -4},
            "kaputt"
        ]);
        let read = lesen(Some(&raw));
        assert_eq!(read.len(), 1);
        assert_eq!(read[0].anzahl, 3);
        assert!(lesen(None).is_empty());
    }
}
