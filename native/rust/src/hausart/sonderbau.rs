//! What the signs on special buildings show: a hotel says hotel, a hall says storage or workshop.
//! Whoever has no line of its own gets the neutral pictures.

use serde::Deserialize;

use super::{DATEI, ohne_ort};

/// The signs that fit one purpose; every one of them is as likely as the others.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Schilder {
    /// Models or groups; "" = all others.
    pub wo: Vec<String>,
    /// Lettering for either kind of sign.
    pub texte: Vec<Text>,
    /// Motifs flat on the front and across the wall.
    pub vorne: Vec<String>,
    pub seitlich: Vec<String>,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Text {
    pub de: String,
    pub en: String,
}

/// The signs that fit `modell`: by its own name, else by its group, else the neutral ones.
pub fn schilder(modell: &str) -> Option<&'static Schilder> {
    let modell = ohne_ort(modell);
    let gruppe = modell.split('/').next().unwrap_or("");
    let alle = &DATEI.sonderbau_schilder;
    [modell, gruppe, ""]
        .iter()
        .find_map(|k| alle.values().find(|s| s.wo.iter().any(|w| w == k)))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::hausart::MAX_TEXT_SEITLICH;
    use serde_json::Value;
    use std::collections::HashSet;

    #[test]
    fn signs_name_what_the_building_is() {
        let says = |m: &str, motif: &str| schilder(m).unwrap().vorne.iter().any(|v| v == motif);
        assert!(says("hochhaeuser/hotel_neon", "quer_hotel"));
        assert!(says("stadtbauten/lagerhalle", "quer_lager"));
        assert!(says("stadtbauten/halle_werkstatt@3,4", "quer_werkstatt"));
        assert!(says("hochhaeuser/buero_glas", "quer_buero"));
        assert!(!says("unknown/model", "quer_buero"));
    }

    #[test]
    fn every_line_is_complete() {
        let motive: Value = serde_json::from_str(include_str!(
            "../../../../resources/config/city_neon_signs.json"
        ))
        .unwrap();
        let da = |name: &String, kind: &str| {
            let has = |name: String| {
                (motive.as_array().unwrap().iter()).any(|m| m["name"] == name && m["kind"] == kind)
            };
            has(name.clone()) || (has(format!("{name}_de")) && has(format!("{name}_en")))
        };
        let gruppen: HashSet<&str> = (DATEI.sonderbauten.iter())
            .filter_map(|m| m.split('/').next())
            .collect();
        let mut orte = HashSet::new();
        for (zweck, s) in &DATEI.sonderbau_schilder {
            assert!(s.vorne.iter().all(|m| da(m, "band")), "{zweck}");
            assert!(s.seitlich.iter().all(|m| da(m, "blade")), "{zweck}");
            assert!(s.vorne.len() + s.texte.len() > 0, "{zweck}: nothing flat");
            assert!(
                s.seitlich.len() + s.texte.len() > 0,
                "{zweck}: nothing upright"
            );
            for t in s.texte.iter().flat_map(|t| [&t.de, &t.en]) {
                let n = t.chars().count();
                assert!((1..=MAX_TEXT_SEITLICH).contains(&n), "{zweck}: {t}");
            }
            for w in &s.wo {
                let bekannt = w.is_empty() || gruppen.contains(w.as_str());
                assert!(bekannt || DATEI.sonderbauten.contains(w), "{zweck}: {w}");
                assert!(orte.insert(w), "{w} stands twice");
            }
        }
        assert!(orte.contains(&String::new()), "no neutral signs");
    }
}
