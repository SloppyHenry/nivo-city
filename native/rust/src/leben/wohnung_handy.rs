//! The apartment as the phone app (NivOS "Wohnung") draws it: the stored state plus what the
//! app has no catalog for: room size and door, names, footprints and sale value of the pieces,
//! the names of wall and floor, and the surfaces one can choose.

use serde_json::{Value, json};

use super::moebel_katalog::{self as kat, VERKAUF_PROZENT};

/// `stand` (as `wohnung_stand` carries it) enriched for the app; unknown parts keep their id.
pub fn fuer_handy(stand: &Value) -> Value {
    let mut out = stand.clone();
    let raum = kat::raum(stand["typ"].as_str().unwrap_or(""));
    out["raum"] = json!({
        "breite": raum.breite, "tiefe": raum.tiefe, "tuer_x": raum.tuer_x, "tuer_z": raum.tuer_z,
    });
    if let Some(moebel) = out["moebel"].as_array_mut() {
        for m in moebel {
            let id = m["teil"].as_str().unwrap_or("").to_string();
            match kat::moebel_by_id(&id) {
                Some(d) => {
                    m["name"] = json!(d.name);
                    m["breite"] = json!(d.breite);
                    m["tiefe"] = json!(d.tiefe);
                    m["montage"] = json!(d.montage);
                    m["erloes"] = json!(d.preis * VERKAUF_PROZENT / 100);
                }
                None => m["name"] = json!(id),
            }
        }
    }
    for key in ["wand", "boden"] {
        let id = stand[key].as_str().unwrap_or("");
        let name = kat::oberflaeche_by_id(id).map_or(id, |o| o.name);
        out[format!("{key}_name")] = json!(name);
    }
    out["oberflaechen"] = json!(kat::OBERFLAECHEN);
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn namen_masse_und_erloes() {
        let stand = json!({
            "typ": "innen/wohnen/einzimmer",
            "wand": kat::OBERFLAECHEN[0].id,
            "boden": "gibt_es_nicht",
            "moebel": [
                {"uid": "1", "teil": "aquarium_neon", "x": 0.0, "z": 0.0, "rot": 0},
                {"uid": "2", "teil": "raumschiff", "x": 1.0, "z": 1.0, "rot": 0},
            ],
        });
        let h = fuer_handy(&stand);
        assert_eq!(h["raum"]["breite"], 5.0);
        assert_eq!(h["moebel"][0]["name"], "Aquarium Neon");
        assert_eq!(h["moebel"][0]["erloes"], 590 * VERKAUF_PROZENT / 100);
        assert_eq!(h["moebel"][1]["name"], "raumschiff");
        assert_eq!(h["wand_name"], kat::OBERFLAECHEN[0].name);
        assert_eq!(h["boden_name"], "gibt_es_nicht");
        assert!(h["oberflaechen"].as_array().is_some_and(|a| !a.is_empty()));
    }
}
