//! Several homes per player: besides the home they live in, every bought apartment the
//! player uses or keeps empty (`eigentum.rs`, state `selbst`/`leer`) can be furnished.
//! A bought apartment's room model is `wohnung:<address>`; its size comes from the cut of
//! the apartment (`interior/wohnung.rs`). Furnishing is stored per home under a key: the
//! player id for the home, `<player id>|<address>` for a bought one.

use serde_json::Value;

use super::eigentum;
use super::moebel_katalog::RaumSpec;
use crate::interior::wohnung;

/// Room model prefix of a bought apartment.
pub const PREFIX: &str = "wohnung:";
/// Marker in [`RaumSpec::typ`] for room models made from an address.
pub const TYP_MARKE: &str = "wohnung:";
/// Clearance from the inside of the outer wall (m).
const RAND: f64 = 0.1;

/// Storage key of the furnishing of `besitzer`'s home `adresse` (`""` = the home they live in).
pub fn schluessel(besitzer: &str, adresse: &str) -> String {
    if adresse.is_empty() {
        besitzer.to_string()
    } else {
        format!("{besitzer}|{adresse}")
    }
}

/// The player a furnishing key belongs to (their furniture storage is shared by all homes).
pub fn spieler_von(schluessel: &str) -> &str {
    schluessel.split('|').next().unwrap_or(schluessel)
}

/// Room model of bought apartment `adresse`.
pub fn typ_von(adresse: &str) -> String {
    format!("{PREFIX}{adresse}")
}

/// Room of model `typ` when it names a bought apartment: the whole floor of the cut as one
/// room, the entrance on the front wall (−z).
pub fn raum(typ: &str) -> Option<RaumSpec> {
    let a = wohnung::adresse(typ.strip_prefix(PREFIX)?)?;
    let z = wohnung::zuschnitt(&a);
    let breite = (z.breite - 2.0 * RAND).max(2.0);
    let tiefe = (z.tiefe - 2.0 * RAND).max(2.0);
    Some(RaumSpec {
        typ: TYP_MARKE,
        breite,
        tiefe,
        hoehe: z.stil.hoehe(),
        tuer_x: (z.tuer - 0.5) * breite,
        tuer_z: -tiefe * 0.5,
    })
}

/// Whether `typ` is a valid bought-apartment room model.
pub fn ist_wohnung(typ: &str) -> bool {
    raum(typ).is_some()
}

/// Checks that the player (their `leben` JSON) may furnish `adresse` and returns its room
/// model: they must own it and use it themselves or keep it empty (no tenant inside).
pub fn einrichtbar(leben: &Value, adresse: &str) -> Result<String, &'static str> {
    let e = leben["eigentum"]
        .as_array()
        .into_iter()
        .flatten()
        .find(|e| e["adresse"].as_str() == Some(adresse))
        .ok_or("Diese Wohnung gehört dir nicht")?;
    match e["stand"].as_str().unwrap_or("") {
        eigentum::SELBST | eigentum::LEER => {}
        _ => return Err("Die Wohnung ist vermietet"),
    }
    let typ = typ_von(adresse);
    if ist_wohnung(&typ) {
        Ok(typ)
    } else {
        Err("Diese Wohnung gibt es nicht")
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    const ADR: &str = "altstadt/haus_a@10,20#2.1";

    #[test]
    fn keys_keep_the_home_and_separate_bought_flats() {
        assert_eq!(schluessel("p1", ""), "p1");
        assert_eq!(schluessel("p1", ADR), format!("p1|{ADR}"));
        assert_eq!(spieler_von(&schluessel("p1", ADR)), "p1");
        assert_eq!(spieler_von("p1"), "p1");
    }

    #[test]
    fn a_bought_flat_has_a_room_from_its_cut() {
        let r = raum(&typ_von(ADR)).expect("room");
        assert!(r.breite > 4.0 && r.tiefe > 4.0);
        assert!(r.tuer_x.abs() <= r.breite * 0.5);
        assert!((r.tuer_z + r.tiefe * 0.5).abs() < 1e-9);
        assert!(raum("innen/wohnen/einzimmer").is_none());
        assert!(raum("wohnung:kaputt").is_none());
    }

    #[test]
    fn only_own_used_or_empty_flats_can_be_furnished() {
        let leben = json!({"eigentum": [
            {"adresse": ADR, "stand": "selbst"},
            {"adresse": "altstadt/haus_a@10,20#3.1", "stand": "vermietet"},
        ]});
        assert_eq!(einrichtbar(&leben, ADR), Ok(typ_von(ADR)));
        assert!(einrichtbar(&leben, "altstadt/haus_a@10,20#3.1").is_err());
        assert!(einrichtbar(&leben, "altstadt/haus_a@10,20#4.1").is_err());
    }
}
