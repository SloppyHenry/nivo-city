//! The stereo of a tuned car heard by others: which track sounds since when, and how big the
//! stereo is. The server decides ([`fuer_andere`]) and sends no sound, only this.

use serde_json::{Value, json};

use super::musik::{FAHRZEUG, Katalog, Musik, hoerbar, position};
use super::tuning::Bauplan;

const ANLAGE: &str = "nc_koffer_anlage_";
/// The stereo from before the three sizes sounds like the smallest one.
const ALTE_ANLAGE: &str = "nc_koffer_sound";

/// Size of the stereo in the boot: 1 to 3, 0 without one.
pub fn stufe(p: &Bauplan) -> i64 {
    if p.kofferraum == ALTE_ANLAGE {
        return 1;
    }
    let zahl = p.kofferraum.strip_prefix(ANLAGE);
    zahl.and_then(|z| z.parse().ok())
        .filter(|z| (1..=3).contains(z))
        .unwrap_or(0)
}

/// What others hear from a car with a stereo of size `stufe` while its driver has it turned up:
/// `titel` (id in the catalog), `beginn_ms` (when it started, server clock), `stufe` and `laut`
/// (0 to 100). None while nothing sounds outside.
pub fn fuer_andere(m: &Musik, k: &Katalog, jetzt_ms: i64, stufe: i64) -> Option<Value> {
    if stufe < 1 || !m.laut || m.lautstaerke == 0 || !hoerbar(m, FAHRZEUG) {
        return None;
    }
    k.titel(&m.titel)?;
    let beginn = jetzt_ms - position(m, jetzt_ms);
    Some(json!({
        "titel": m.titel, "beginn_ms": beginn, "stufe": stufe.min(3), "laut": m.lautstaerke,
    }))
}

#[cfg(test)]
mod tests {
    use super::super::musik::{KATALOG, aendern, fortschreiben};
    use super::*;

    fn mit(id: &str) -> Bauplan {
        Bauplan {
            kofferraum: id.into(),
            ..Bauplan::werk()
        }
    }

    #[test]
    fn the_part_in_the_boot_gives_the_size() {
        for (id, soll) in [
            ("", 0),
            ("nc_koffer_led", 0),
            ("nc_koffer_sound", 1),
            ("nc_koffer_anlage_1", 1),
            ("nc_koffer_anlage_3", 3),
            ("nc_koffer_anlage_9", 0),
        ] {
            assert_eq!(stufe(&mit(id)), soll, "{id}");
        }
    }

    #[test]
    fn heard_only_while_turned_up() {
        let (mut m, jetzt) = (Musik::default(), 1_800_000_000_000);
        fortschreiben(&mut m, &KATALOG, jetzt);
        assert_eq!(fuer_andere(&m, &KATALOG, jetzt, 2), None, "quiet at first");
        let laut = |an: bool| json!({"aktion": "laut", "an": an});
        aendern(&mut m, &KATALOG, &laut(true), jetzt).unwrap();
        let v = fuer_andere(&m, &KATALOG, jetzt, 2).unwrap();
        assert_eq!(v["titel"], json!(m.titel));
        assert_eq!(v["stufe"], json!(2));
        assert!(v["beginn_ms"].as_i64().unwrap() <= jetzt);
        assert_eq!(
            fuer_andere(&m, &KATALOG, jetzt + 900, 2),
            Some(v),
            "same while it runs"
        );
        assert_eq!(fuer_andere(&m, &KATALOG, jetzt, 0), None, "no stereo");
        aendern(&mut m, &KATALOG, &json!({"aktion": "pause"}), jetzt).unwrap();
        assert_eq!(fuer_andere(&m, &KATALOG, jetzt, 2), None, "paused");
        aendern(&mut m, &KATALOG, &json!({"aktion": "spielen"}), jetzt).unwrap();
        aendern(&mut m, &KATALOG, &laut(false), jetzt).unwrap();
        assert_eq!(fuer_andere(&m, &KATALOG, jetzt, 2), None);
        assert!(aendern(&mut m, &KATALOG, &json!({"aktion": "laut", "an": 7}), jetzt).is_err());
    }
}
