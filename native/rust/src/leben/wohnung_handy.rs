//! The apartment as the phone app (NivOS "Wohnung") draws it: the stored state plus what the
//! app has no catalog for: room size and door, names, footprints and sale value of the pieces,
//! the names of wall and floor, and the surfaces one can choose.

use serde_json::{Value, json};

use super::moebel_angebot::{self as angebot, ONLINE};
use super::moebel_katalog::{self as kat, VERKAUF_PROZENT};
use super::moebel_lager;

/// `stand` (as `wohnung_stand` carries it) enriched for the app; unknown parts keep their id.
pub fn fuer_handy(stand: &Value) -> Value {
    let mut out = stand.clone();
    let raum = kat::raum(stand["typ"].as_str().unwrap_or(""));
    out["raum"] = json!({
        "breite": raum.breite, "tiefe": raum.tiefe, "hoehe": raum.hoehe, "decke": raum.decke, "tuer_x": raum.tuer_x, "tuer_z": raum.tuer_z,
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
                    m["ablage"] = json!(d.ablage);
                    m["nutzung"] = json!(super::einrichtung_nutzung::nutzung(d));
                    m["erloes"] = json!(d.preis * VERKAUF_PROZENT / 100);
                }
                None => m["name"] = json!(id),
            }
        }
    }
    for key in ["wand", "boden", "decke"] {
        let id = stand[key].as_str().unwrap_or("");
        let name = kat::oberflaeche_by_id(id).map_or(id, |o| o.name);
        out[format!("{key}_name")] = json!(name);
    }
    out["oberflaechen"] = json!(kat::OBERFLAECHEN);
    out
}

/// The shop app's catalog: offers of the online way, the most pieces per purchase, the
/// colours, and the own storage `lager` with names, sizes and sale value of every entry.
pub fn katalog(lager: &Value) -> Value {
    let posten: Vec<Value> = moebel_lager::lesen(Some(lager))
        .into_iter()
        .map(|p| {
            let d = kat::moebel_by_id(&p.teil);
            json!({
                "teil": p.teil, "farbe": p.farbe, "anzahl": p.anzahl,
                "name": d.map_or(p.teil.as_str(), |d| d.name.as_str()),
                "kategorie": d.map_or("", |d| d.kategorie.as_str()),
                "untergruppe": d.map_or("", |d| d.untergruppe.as_str()),
                "montage": d.map_or("", |d| d.montage.as_str()),
                "aufstellbar": d.is_some_and(|d| d.aufstellbar),
                "breite": d.map_or(0.0, |d| d.breite),
                "tiefe": d.map_or(0.0, |d| d.tiefe),
                "erloes": d.map_or(0, |d| d.preis * VERKAUF_PROZENT / 100),
            })
        })
        .collect();
    json!({
        "angebote": angebot::angebote(ONLINE),
        "pakete": super::einrichtung_pakete::liste(),
        "max_menge": angebot::max_menge(),
        "farben": kat::FARBEN,
        "lager": posten,
    })
}

/// The player's apartments for the furnishing app: the home they live in (`typ` = its
/// room model) can be furnished, bought apartments (`leben.eigentum`) are listed with
/// their state; those the player uses or keeps empty can be furnished too
/// (`wohnung_raum.rs`), each with its own furnishing.
pub fn wohnungen(leben: &Value, typ: &str) -> Value {
    let raum = kat::raum(typ);
    let mut liste = vec![json!({
        "adresse": "", "name": "Mein Zuhause", "typ": raum.typ, "stand": "selbst",
        "einrichtbar": true,
    })];
    for e in leben["eigentum"].as_array().into_iter().flatten() {
        let adresse = e["adresse"].as_str().unwrap_or("");
        if adresse.is_empty() {
            continue;
        }
        let mut eine = |adresse: &str, name: String| {
            let typ = super::wohnung_raum::einrichtbar(leben, adresse).unwrap_or_default();
            liste.push(json!({
                "adresse": adresse,
                "name": name,
                "typ": typ,
                "stand": e["stand"].as_str().unwrap_or(""),
                "einrichtbar": !typ.is_empty(),
            }));
        };
        let ebenen = super::hausraeume::ebenen(adresse);
        if ebenen.is_empty() {
            eine(adresse, adresse.replace('#', " · Wohnung "));
        }
        let haus = adresse.split('#').next().unwrap_or("");
        for (ebene, name) in ebenen {
            eine(&ebene, format!("{haus} · {name}"));
        }
    }
    json!({ "liste": liste })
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
        assert_eq!(h["raum"]["breite"], 7.0);
        assert_eq!(h["moebel"][0]["name"], "Aquarium Neon");
        assert_eq!(h["moebel"][0]["erloes"], 590 * VERKAUF_PROZENT / 100);
        assert_eq!(h["moebel"][1]["name"], "raumschiff");
        assert_eq!(h["wand_name"], kat::OBERFLAECHEN[0].name);
        assert_eq!(h["boden_name"], "gibt_es_nicht");
        assert!(h["oberflaechen"].as_array().is_some_and(|a| !a.is_empty()));
    }

    #[test]
    fn katalog_mit_lager_und_nur_online_wegen() {
        let k = katalog(&json!([{"teil": "sofa_solide", "farbe": "cyan", "anzahl": 2}]));
        assert_eq!(k["lager"][0]["anzahl"], 2);
        assert_eq!(k["lager"][0]["farbe"], "cyan");
        assert!(k["lager"][0]["erloes"].as_i64().unwrap() > 0);
        let angebote = k["angebote"].as_array().unwrap();
        assert!(angebote.iter().all(|a| a["weg"] != "geschaeft"));
        assert!(
            katalog(&Value::Null)["lager"]
                .as_array()
                .unwrap()
                .is_empty()
        );
    }

    #[test]
    fn wohnungen_zuhause_zuerst() {
        let leben = json!({"eigentum": [{"adresse": "haeuser/villa#2", "stand": "vermietet"}]});
        let w = wohnungen(&leben, "innen/wohnen/loft");
        assert_eq!(w["liste"][0]["einrichtbar"], true);
        assert_eq!(w["liste"][0]["typ"], "innen/wohnen/loft");
        assert_eq!(w["liste"][1]["adresse"], "haeuser/villa#2");
        assert_eq!(w["liste"][1]["einrichtbar"], false);
        assert_eq!(
            wohnungen(&Value::Null, "")["liste"]
                .as_array()
                .unwrap()
                .len(),
            1
        );
    }

    #[test]
    fn eigene_genutzte_wohnungen_sind_einrichtbar() {
        let adr = "altstadt/haus_a@10,20#2.1";
        let leben = json!({"eigentum": [{"adresse": adr, "stand": "leer"}]});
        let w = wohnungen(&leben, "");
        assert_eq!(w["liste"][1]["einrichtbar"], true);
        assert_eq!(w["liste"][1]["typ"], format!("wohnung:{adr}"));
    }
}
