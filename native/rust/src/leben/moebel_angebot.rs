//! The furniture trade: one offer catalog for the furniture shop of the city and the phone
//! app, one purchase rule for both ways, delivery into the player's storage
//! (`moebel_lager.rs`). Which piece is sold on which way is data (`moebel_angebote.json`).

use std::sync::LazyLock;

use serde::{Deserialize, Serialize};

use super::moebel_katalog::{self as kat, MoebelDef, VERKAUF_PROZENT};
use super::moebel_lager::{self as lager, Lager};

/// Way of buying: standing in the furniture shop or with the phone.
pub const GESCHAEFT: &str = "geschaeft";
pub const ONLINE: &str = "online";
/// Way of an offer sold on both ways.
pub const BEIDE: &str = "beide";

#[derive(Debug, Deserialize)]
struct Regeln {
    max_menge: i64,
    nicht_im_handel_endung: Vec<String>,
    nur_geschaeft_stil: Vec<String>,
    nur_online_kategorie: Vec<String>,
    nur_geschaeft: Vec<String>,
    nur_online: Vec<String>,
    selten: Vec<String>,
}

static REGELN: LazyLock<Regeln> = LazyLock::new(|| {
    serde_json::from_str(include_str!("moebel_angebote.json"))
        .expect("moebel_angebote.json is checked by the tests")
});

/// One piece on offer.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Angebot {
    pub teil: String,
    pub name: String,
    pub kategorie: String,
    pub untergruppe: String,
    pub stil: String,
    pub montage: String,
    pub preis: i64,
    /// What the player gets back when selling it.
    pub erloes: i64,
    pub breite: f64,
    pub tiefe: f64,
    pub hoehe: f64,
    /// `beide`, `geschaeft` or `online`.
    pub weg: String,
    pub selten: bool,
}

/// Most pieces per purchase.
pub fn max_menge() -> i64 {
    REGELN.max_menge
}

fn weg_von(d: &MoebelDef) -> Option<&'static str> {
    let r = &*REGELN;
    if r.nicht_im_handel_endung.iter().any(|e| d.id.ends_with(e)) {
        return None;
    }
    if r.nur_geschaeft.contains(&d.id) || r.nur_geschaeft_stil.contains(&d.stil) {
        return Some(GESCHAEFT);
    }
    if r.nur_online.contains(&d.id) || r.nur_online_kategorie.contains(&d.kategorie) {
        return Some(ONLINE);
    }
    Some(BEIDE)
}

fn aus(d: &MoebelDef, weg: &str) -> Angebot {
    Angebot {
        teil: d.id.clone(),
        name: d.name.clone(),
        kategorie: d.kategorie.clone(),
        untergruppe: d.untergruppe.clone(),
        stil: d.stil.clone(),
        montage: d.montage.clone(),
        preis: d.preis,
        erloes: d.preis * VERKAUF_PROZENT / 100,
        breite: d.breite,
        tiefe: d.tiefe,
        hoehe: d.hoehe,
        weg: weg.to_string(),
        selten: REGELN.selten.contains(&d.id),
    }
}

/// Every piece in trade, sorted by name; `weg` empty = all ways, else what that way sells.
pub fn angebote(weg: &str) -> Vec<Angebot> {
    let mut out: Vec<Angebot> = kat::katalog()
        .iter()
        .filter(|d| d.preis > 0)
        .filter_map(|d| weg_von(d).map(|w| aus(d, w)))
        .filter(|a| weg.is_empty() || a.weg == BEIDE || a.weg == weg)
        .collect();
    out.sort_by(|a, b| a.name.cmp(&b.name));
    out
}

/// The offer of `teil` (any way), if it is in trade.
pub fn angebot(teil: &str) -> Option<Angebot> {
    let d = kat::moebel_by_id(teil).filter(|d| d.preis > 0)?;
    weg_von(d).map(|w| aus(d, w))
}

/// Buys `menge` pieces of `teil` in `farbe` on `weg` into `lager`; returns the price.
/// All or nothing: on an error the storage stays as it was.
pub fn kaufen(
    l: &mut Lager,
    teil: &str,
    farbe: &str,
    menge: i64,
    weg: &str,
    bar: i64,
) -> Result<i64, &'static str> {
    let a = angebot(teil).ok_or("Das gibt es nicht zu kaufen")?;
    if weg != GESCHAEFT && weg != ONLINE {
        return Err("Unbekannter Kaufweg");
    }
    if a.weg != BEIDE && a.weg != weg {
        return Err(if a.weg == GESCHAEFT {
            "Das gibt es nur im Möbelgeschäft"
        } else {
            "Das gibt es nur online"
        });
    }
    if menge < 1 || menge > max_menge() {
        return Err("Diese Menge geht nicht");
    }
    let kosten = a.preis * menge;
    if kosten > bar {
        return Err("Dafür reicht dein Bargeld nicht");
    }
    if !lager::legen(l, teil, farbe, menge) {
        return Err("Dein Möbellager ist voll");
    }
    Ok(kosten)
}

/// Sells `menge` stored pieces of `teil` in `farbe`; returns the money paid out.
pub fn verkaufen(l: &mut Lager, teil: &str, farbe: &str, menge: i64) -> Result<i64, &'static str> {
    let d = kat::moebel_by_id(teil).ok_or("Unbekanntes Möbelstück")?;
    if !lager::nehmen_genau(l, teil, farbe, menge) {
        return Err("So viel liegt nicht im Lager");
    }
    Ok(d.preis * VERKAUF_PROZENT / 100 * menge)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rules_load_and_split_the_ways() {
        let all = angebote("");
        assert!(all.len() > 100);
        assert!(all.iter().all(|a| !a.teil.ends_with("_schrott")));
        let shop = angebote(GESCHAEFT);
        let phone = angebote(ONLINE);
        assert!(shop.iter().any(|a| a.stil == "luxus"));
        assert!(!phone.iter().any(|a| a.stil == "luxus"));
        assert!(phone.iter().any(|a| a.kategorie == "neon_space"));
        assert!(!shop.iter().any(|a| a.weg == ONLINE));
        assert!(all.iter().any(|a| a.selten));
        for id in REGELN.selten.iter().chain(&REGELN.nur_online) {
            assert!(kat::moebel_by_id(id).is_some(), "unknown part {id}");
        }
    }

    #[test]
    fn buying_needs_money_room_and_the_right_way() {
        let mut l = Lager::new();
        assert_eq!(
            kaufen(&mut l, "stuhl_holz", "standard", 2, ONLINE, 10_000),
            Ok(2 * kat::moebel_by_id("stuhl_holz").unwrap().preis)
        );
        assert_eq!(lager::bestand(&l, "stuhl_holz"), 2);
        let luxus = angebote(GESCHAEFT)
            .into_iter()
            .find(|a| a.weg == GESCHAEFT)
            .unwrap();
        assert_eq!(
            kaufen(&mut l, &luxus.teil, "standard", 1, ONLINE, 99_999),
            Err("Das gibt es nur im Möbelgeschäft")
        );
        assert_eq!(
            kaufen(&mut l, "stuhl_holz", "standard", 1, GESCHAEFT, 1),
            Err("Dafür reicht dein Bargeld nicht")
        );
        assert!(kaufen(&mut l, "stuhl_schrott", "standard", 1, GESCHAEFT, 999).is_err());
        assert!(kaufen(&mut l, "stuhl_holz", "standard", 0, GESCHAEFT, 999).is_err());
        assert_eq!(
            lager::bestand(&l, "stuhl_holz"),
            2,
            "refusals change nothing"
        );
    }

    #[test]
    fn selling_from_storage_pays_the_sale_share() {
        let mut l = Lager::new();
        let preis = kaufen(&mut l, "sofa_solide", "cyan", 1, GESCHAEFT, 9999).unwrap();
        assert_eq!(
            verkaufen(&mut l, "sofa_solide", "standard", 1),
            Err("So viel liegt nicht im Lager")
        );
        assert_eq!(
            verkaufen(&mut l, "sofa_solide", "cyan", 1),
            Ok(preis * VERKAUF_PROZENT / 100)
        );
        assert!(l.is_empty());
    }
}
