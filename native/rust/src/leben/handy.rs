//! Phone settings (player section `handy`), docs/companion/PROTOCOL.md.
//!
//! A change names only the keys it sets and is refused as a whole if any value is invalid.
//! A stored section is read leniently: broken keys keep their default.

use std::collections::BTreeMap;

use serde::Serialize;
use serde_json::Value;

/// Most apps in a list or in the notification map.
const MAX_APPS: usize = 64;
const MAX_ID: usize = 32;
const TAG: i64 = 24 * 60;

pub const FEHLER_UNGUELTIG: &str = "Diese Einstellung ist ungültig";

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Ruhezeiten {
    pub an: bool,
    /// Minutes after midnight.
    pub von: i64,
    pub bis: i64,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Datenschutz {
    pub online_sichtbar: bool,
    pub ruf_sichtbar: bool,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Handy {
    pub hintergrund: String,
    pub modus: String,
    pub akzent: String,
    pub schrift: String,
    pub anordnung: Vec<String>,
    pub sprache: String,
    pub zeitformat: String,
    pub einheiten: String,
    pub benachrichtigungen: BTreeMap<String, bool>,
    pub ruhezeiten: Ruhezeiten,
    pub datenschutz: Datenschutz,
    /// Managed by the store, not by `handy_aendern`.
    pub installiert: Vec<String>,
    /// Face expression of the avatar portrait used as profile picture.
    pub profilbild: String,
}

impl Default for Handy {
    fn default() -> Handy {
        Handy {
            hintergrund: "standard".into(),
            modus: "dunkel".into(),
            akzent: "#7b5cff".into(),
            schrift: "normal".into(),
            anordnung: Vec::new(),
            sprache: "de".into(),
            zeitformat: "24h".into(),
            einheiten: "metrisch".into(),
            benachrichtigungen: BTreeMap::new(),
            ruhezeiten: Ruhezeiten {
                an: false,
                von: 22 * 60,
                bis: 7 * 60,
            },
            datenschutz: Datenschutz {
                online_sichtbar: true,
                ruf_sichtbar: false,
            },
            installiert: {
                let mut apps = vec![
                    "jobs".to_string(),
                    "auftraege".to_string(),
                    "eauto".to_string(),
                    "laden".to_string(),
                    "navi".to_string(),
                    "taxi".to_string(),
                    "inventar".to_string(),
                    "wohnung".to_string(),
                    "shop".to_string(),
                ];
                super::laden::system_ergaenzen(&mut apps);
                apps
            },
            profilbild: "froh".into(),
        }
    }
}

type Ergebnis<T> = Result<T, &'static str>;

fn ok<T>(value: Option<T>) -> Ergebnis<T> {
    value.ok_or(FEHLER_UNGUELTIG)
}

fn id(text: &str) -> bool {
    (1..=MAX_ID).contains(&text.len())
        && text
            .bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b"_.-".contains(&b))
}

fn app_id(v: &Value) -> Ergebnis<String> {
    ok(v.as_str().filter(|s| id(s)).map(String::from))
}

fn eines(v: &Value, erlaubt: &[&str]) -> Ergebnis<String> {
    ok(v.as_str().filter(|s| erlaubt.contains(s)).map(String::from))
}

fn farbe(v: &Value) -> Ergebnis<String> {
    ok(v.as_str()
        .filter(|s| {
            s.len() == 7 && s.starts_with('#') && s[1..].bytes().all(|b| b.is_ascii_hexdigit())
        })
        .map(str::to_ascii_lowercase))
}

fn apps(v: &Value) -> Ergebnis<Vec<String>> {
    let list = ok(v.as_array().filter(|a| a.len() <= MAX_APPS))?;
    let mut out: Vec<String> = Vec::new();
    for item in list {
        let name = app_id(item)?;
        if out.contains(&name) {
            return Err(FEHLER_UNGUELTIG);
        }
        out.push(name);
    }
    Ok(out)
}

fn schalter(v: &Value) -> Ergebnis<bool> {
    ok(v.as_bool())
}

/// A minute of the day; Godot writes whole numbers as floats.
fn minute(v: &Value) -> Ergebnis<i64> {
    ok(v.as_f64()
        .filter(|f| f.fract() == 0.0 && *f >= 0.0 && *f < TAG as f64)
        .map(|f| f as i64))
}

fn setzen(h: &mut Handy, key: &str, v: &Value) -> Ergebnis<()> {
    match key {
        "hintergrund" => h.hintergrund = app_id(v)?,
        "modus" => h.modus = eines(v, &["hell", "dunkel", "system"])?,
        "akzent" => h.akzent = farbe(v)?,
        "schrift" => h.schrift = eines(v, &["klein", "normal", "gross"])?,
        "anordnung" => h.anordnung = apps(v)?,
        "sprache" => h.sprache = eines(v, &["de", "en"])?,
        "zeitformat" => h.zeitformat = eines(v, &["24h", "12h"])?,
        "einheiten" => h.einheiten = eines(v, &["metrisch", "imperial"])?,
        "installiert" => h.installiert = apps(v)?,
        "profilbild" => h.profilbild = app_id(v)?,
        "benachrichtigungen" => {
            let map = ok(v.as_object().filter(|m| m.len() <= MAX_APPS))?;
            let mut out = BTreeMap::new();
            for (name, on) in map {
                if !id(name) {
                    return Err(FEHLER_UNGUELTIG);
                }
                out.insert(name.clone(), schalter(on)?);
            }
            h.benachrichtigungen = out;
        }
        "ruhezeiten" => {
            for (name, value) in ok(v.as_object())? {
                match name.as_str() {
                    "an" => h.ruhezeiten.an = schalter(value)?,
                    "von" => h.ruhezeiten.von = minute(value)?,
                    "bis" => h.ruhezeiten.bis = minute(value)?,
                    _ => return Err(FEHLER_UNGUELTIG),
                }
            }
        }
        "datenschutz" => {
            for (name, value) in ok(v.as_object())? {
                match name.as_str() {
                    "online_sichtbar" => h.datenschutz.online_sichtbar = schalter(value)?,
                    "ruf_sichtbar" => h.datenschutz.ruf_sichtbar = schalter(value)?,
                    _ => return Err(FEHLER_UNGUELTIG),
                }
            }
        }
        _ => return Err(FEHLER_UNGUELTIG),
    }
    Ok(())
}

/// A stored section; anything broken keeps its default.
pub fn lesen(v: &Value) -> Handy {
    let mut out = Handy::default();
    for (key, value) in v.as_object().into_iter().flatten() {
        let mut next = out.clone();
        if setzen(&mut next, key, value).is_ok() {
            out = next;
        }
    }
    super::laden::system_ergaenzen(&mut out.installiert);
    out
}

/// Applies a change, all or nothing.
pub fn aendern(handy: &mut Handy, aenderung: &Value) -> Ergebnis<()> {
    let map = ok(aenderung.as_object().filter(|m| !m.is_empty()))?;
    let mut next = handy.clone();
    // Installing goes through the store, which also takes the money.
    if map.contains_key("installiert") {
        return Err(FEHLER_UNGUELTIG);
    }
    for (key, value) in map {
        setzen(&mut next, key, value)?;
    }
    *handy = next;
    Ok(())
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn a_change_sets_only_the_named_keys() {
        let mut handy = Handy::default();
        let change = json!({"modus": "hell", "akzent": "#FF0000", "ruhezeiten": {"an": true},
            "benachrichtigungen": {"jobs": false}, "anordnung": ["jobs", "status"]});
        aendern(&mut handy, &change).unwrap();
        assert_eq!(
            (handy.modus.as_str(), handy.akzent.as_str()),
            ("hell", "#ff0000")
        );
        assert!(handy.ruhezeiten.an);
        assert_eq!(handy.ruhezeiten.von, 22 * 60);
        assert_eq!(handy.sprache, "de");
        assert_eq!(lesen(&serde_json::to_value(&handy).unwrap()), handy);
    }

    #[test]
    fn one_bad_value_refuses_the_whole_change() {
        for bad in [
            json!({"modus": "hell", "akzent": "rot"}),
            json!({"unbekannt": 1}),
            json!({"anordnung": ["a", "a"]}),
            json!({"installiert": ["A B"]}),
            json!({"ruhezeiten": {"von": 1440}}),
            json!({"datenschutz": {"online_sichtbar": 1}}),
            json!({}),
            json!(7),
        ] {
            let mut handy = Handy::default();
            assert!(aendern(&mut handy, &bad).is_err(), "{bad}");
            assert_eq!(handy, Handy::default(), "{bad}");
        }
    }

    #[test]
    fn reading_keeps_the_good_keys() {
        let out = lesen(&json!({"modus": "pink", "sprache": "en", "ruhezeiten": {"von": 60.0}}));
        assert_eq!(out.modus, "dunkel");
        assert_eq!(out.sprache, "en");
        assert_eq!(out.ruhezeiten.von, 60);
    }
}
