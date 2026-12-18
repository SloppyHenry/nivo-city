//! The till of the shops (`geschaeft.rs`): prices at the admin's factor and the list of shops
//! for the phone's map.

use serde_json::{Value, json};

use super::geschaeft::{ARTEN, Art, Ware, art, offen};
use super::geschaeft_ort::Ort;
use super::inventar;

/// Prices as the server admin sets them: factor in percent of the catalog price.
pub const PROZENT_NORMAL: i64 = 100;
pub const PROZENT_MIN: i64 = 10;
pub const PROZENT_MAX: i64 = 1000;

/// What the till knows: the player's cash, the game hour and the price factor (percent).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Kasse {
    pub bargeld: i64,
    pub stunde: f64,
    pub prozent: i64,
}

/// Price of one piece of `ware` at `prozent` of the catalog price, rounded, at least 1 CR.
/// An item never costs less than the shop pays back for it (`gegenstaende.json`).
pub fn stueckpreis(ware: &Ware, prozent: i64) -> i64 {
    if ware.art == "moebel" {
        // Furniture costs the same in the shop and online (`moebel_angebot.rs`).
        return ware.preis;
    }
    let p = (ware.preis * prozent.clamp(PROZENT_MIN, PROZENT_MAX) + 50) / 100;
    let ruecknahme = match ware.art.as_str() {
        "gegenstand" => inventar::gegenstand(&ware.id).map_or(0, |d| d.preis + 1),
        _ => 0,
    };
    p.max(1).max(ruecknahme)
}

/// All kinds with the prices at `prozent`.
pub fn arten_zum(prozent: i64) -> Vec<Art> {
    let mut out = ARTEN.clone();
    for w in out.iter_mut().flat_map(|a| a.sortiment.iter_mut()) {
        w.preis = stueckpreis(w, prozent);
    }
    out
}

/// Shops and vending machines for the phone: `{id, art, name, x, z, offen, oeffnet,
/// schliesst}` each, `offen` at game hour `stunde`. Unknown kinds are left out.
pub fn fuer_handy(orte: &[Ort], stunde: f64) -> Vec<Value> {
    orte.iter()
        .filter_map(|o| {
            let a = art(&o.art)?;
            Some(json!({
                "id": o.id, "art": o.art, "name": a.name, "x": o.x, "z": o.z,
                "offen": offen(a, stunde), "oeffnet": a.oeffnet, "schliesst": a.schliesst,
            }))
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::super::Leben;
    use super::super::geschaeft::{self, kaufen_bei};
    use super::super::geschaeft_ort::{Gebaeude, verteilen};
    use super::*;

    #[test]
    fn the_admin_price_factor_scales_but_never_below_resale() {
        let ramen = geschaeft::art("ramen").unwrap();
        let schale = ramen.sortiment.iter().find(|w| w.id == "ramen").unwrap();
        assert_eq!(stueckpreis(schale, 100), 9);
        assert_eq!(stueckpreis(schale, 200), 18);
        assert_eq!(stueckpreis(schale, 10), 5, "resale is 4 CR");
        assert_eq!(stueckpreis(schale, 5000), 90, "clamped to 1000 %");
        let teuer = arten_zum(150);
        assert_eq!(
            teuer[0].sortiment[0].preis,
            stueckpreis(&ARTEN[0].sortiment[0], 150)
        );
        let mut leben = Leben::neu(0);
        let kasse = Kasse {
            bargeld: 100,
            stunde: 22.0,
            prozent: 200,
        };
        let k = kaufen_bei(&mut leben, "ramen", "ramen", 1, &kasse, &json!({})).unwrap();
        assert_eq!(k.kosten, 18);
    }

    #[test]
    fn the_phone_gets_names_and_opening_state() {
        let g: Vec<Gebaeude> = (0..12)
            .map(|i| Gebaeude {
                modell: if i == 0 {
                    "chinatown/dimsum"
                } else {
                    "aemter/rathaus"
                }
                .into(),
                x: f64::from(i) * 50.0,
                z: 0.0,
                ox: 0.0,
                oz: 1.0,
                breite: 1.0,
            })
            .collect();
        let orte = verteilen(&g);
        let handy = fuer_handy(&orte, 12.0);
        assert_eq!(handy.len(), orte.len());
        let r = handy.iter().find(|o| o["art"] == "ramen").unwrap();
        assert_eq!(
            (r["name"].as_str(), r["offen"].as_bool()),
            (Some("Ramen-Bar"), Some(false))
        );
        assert!(
            fuer_handy(&orte, 22.0)
                .iter()
                .any(|o| o["art"] == "ramen" && o["offen"] == true)
        );
    }
}
