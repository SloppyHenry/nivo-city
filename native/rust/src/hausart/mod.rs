//! What a house is: a shop (with flats above if wanted), a home or a special building. The one
//! source for facade, signs, interior, goods, staff, minimap, people's goals, map editor and
//! map server.
//!
//! The kind belongs to the model (`hausarten.json`); a placed house may only change how its
//! shop is set up (key [`KEY`] of its map entry, [`Wunsch`]). Homes and special buildings take
//! no such change, so a home can never carry advertising.

mod aenderung;
mod auswahl;
mod fensterbild;
mod geschaeft;
mod lage;
mod node;
mod sonderbau;
pub mod standort;
#[cfg(test)]
mod standort_tests;
#[cfg(test)]
mod tests;
mod wunsch;

use std::collections::{BTreeMap, HashMap, HashSet};
use std::sync::LazyLock;

use serde::{Deserialize, Serialize};
use serde_json::Value;

pub use geschaeft::{Ziel, geschaeft, geschaeft_id, mit_geschaeft};
pub use sonderbau::schilder;
pub use wunsch::{Wunsch, pruefen};

/// Key of the changes in a placed building of `karte.json`.
pub const KEY: &str = "laden";
/// Colors of signs, in the order of the neon palette.
pub const FARBEN: [&str; 6] = ["pink", "cyan", "yellow", "green", "orange", "violet"];
/// Longest text above the door and on the narrow upright sign across the wall (characters).
pub const MAX_TEXT: usize = 24;
pub const MAX_TEXT_SEITLICH: usize = 12;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Art {
    Laden,
    Wohnhaus,
    Sonderbau,
}

/// Kind of business.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
pub struct Geschaeft {
    pub de: String,
    pub en: String,
    /// Shop kind in `leben/geschaefte.json` whose goods are sold; "" = none yet.
    pub waren: String,
    /// What people on the street come here for.
    #[serde(default)]
    pub ziel: Ziel,
    /// Fitting motif above the door and for the sign across the wall; "" = lettering only.
    pub vorne: String,
    pub seitlich: String,
    /// Guests sit here (bar, restaurant): behind the panes stand tables, not shelves.
    #[serde(default)]
    pub gaeste: bool,
    /// Further names, handed out by place so that a street does not repeat itself.
    #[serde(default)]
    pub namen: Vec<Name>,
}

/// Name of a shop in both languages with the color of its signs.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
#[serde(deny_unknown_fields)]
pub struct Name {
    pub de: String,
    pub en: String,
    pub farbe: String,
}

/// The preselected shop of a model.
#[derive(Clone, Debug, Deserialize, PartialEq)]
#[serde(deny_unknown_fields)]
pub struct Standard {
    pub geschaeft: String,
    /// Lettering in both languages.
    pub de: String,
    pub en: String,
    pub farbe: String,
    pub vorne: bool,
    pub seitlich: bool,
    /// Flats above; missing where the model has no floors for them.
    #[serde(default)]
    pub wohnungen: Option<bool>,
    /// Frequent models: further kinds of business, one of them chosen by the place of the house.
    #[serde(default)]
    pub auswahl: Vec<String>,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct Datei {
    #[serde(rename = "_doc")]
    _doc: String,
    geschaefte: BTreeMap<String, Geschaeft>,
    laeden: BTreeMap<String, Standard>,
    wohnhaeuser: Vec<String>,
    sonderbauten: Vec<String>,
    /// Towers of [`Art::Sonderbau`] with flats on their floors; all others have rooms only.
    sonderbauten_mit_wohnungen: Vec<String>,
    /// Purpose of special buildings to the signs that fit it.
    sonderbau_schilder: BTreeMap<String, sonderbau::Schilder>,
    #[cfg_attr(not(test), allow(dead_code))]
    keine_haeuser: Vec<String>,
    #[cfg_attr(not(test), allow(dead_code))]
    gruppen_ohne_haeuser: Vec<String>,
    ueber_gassen: Vec<String>,
}

static DATEI: LazyLock<Datei> = LazyLock::new(|| {
    serde_json::from_str(include_str!("hausarten.json"))
        .expect("hausarten.json is checked by the tests")
});

static ARTEN: LazyLock<HashMap<&'static str, Art>> = LazyLock::new(|| {
    let d = &*DATEI;
    let laeden = d.laeden.keys().map(|m| (m.as_str(), Art::Laden));
    let wohnen = d.wohnhaeuser.iter().map(|m| (m.as_str(), Art::Wohnhaus));
    let sonder = d.sonderbauten.iter().map(|m| (m.as_str(), Art::Sonderbau));
    laeden.chain(wohnen).chain(sonder).collect()
});

/// One sign of a shop.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Schild {
    /// Name in `city_neon_signs.json`, "" = lettering only.
    pub motiv: String,
    /// Lettering in both languages; "" = the motif alone.
    pub de: String,
    pub en: String,
    pub farbe: String,
}

/// How a shop is set up.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Laden {
    pub geschaeft: String,
    /// Shop kind in `leben/geschaefte.json`, "" = no goods yet.
    pub waren: String,
    /// Flats above, and whether the model has floors for them.
    pub wohnungen: bool,
    pub wohnungen_moeglich: bool,
    /// Sign above the door and across the wall.
    pub vorne: Option<Schild>,
    pub seitlich: Option<Schild>,
}

/// Everything the other parts of the game need to know about a house.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Haus {
    pub art: Art,
    /// Only for [`Art::Laden`].
    #[serde(skip_serializing_if = "Option::is_none")]
    pub laden: Option<Laden>,
}

/// Kind of `modell` ("group/model", with or without its place `@x,z`); `None` for models that
/// are no houses or not known.
pub fn art(modell: &str) -> Option<Art> {
    ARTEN.get(ohne_ort(modell)).copied()
}

/// The house `modell` with the changes `wunsch` of its map entry. Whatever does not fit is
/// left out, so an old or edited map always gives a complete shop. With its place
/// ("group/model@x,z" in whole meters) a frequent model gets a business of its own there.
pub fn haus(modell: &str, wunsch: &Wunsch) -> Option<Haus> {
    let art = art(modell)?;
    let laden = DATEI.laeden.get(ohne_ort(modell));
    Some(Haus {
        art,
        laden: laden.map(|s| wunsch.anwenden(&s.am_ort(modell, wunsch))),
    })
}

/// Whether `modell` may stand on or across a pedestrian zone: gates, garlands, market rows.
pub fn ueber_gassen(modell: &str) -> bool {
    DATEI.ueber_gassen.iter().any(|m| m == ohne_ort(modell))
}

/// Whether signs may hang on `modell` that are not part of it: never on a home.
pub fn reklame_erlaubt(modell: &str) -> bool {
    art(modell) != Some(Art::Wohnhaus)
}

/// Whether people can rent, buy or live in flats of `modell`: in homes, in shops with floors for
/// them and in a few towers. Hotels, wards and offices have numbered rooms, but no flats. In a
/// model this version does not know the homes of old saves stay.
pub fn hat_wohnungen(modell: &str) -> bool {
    let modell = ohne_ort(modell);
    match art(modell) {
        Some(Art::Wohnhaus) => true,
        Some(Art::Laden) => (DATEI.laeden.get(modell)).is_some_and(|s| s.wohnungen.is_some()),
        Some(Art::Sonderbau) => (DATEI.sonderbauten_mit_wohnungen.iter()).any(|m| m == modell),
        None => true,
    }
}

/// Models with a counted storey of flats, or that are one home as a whole.
static BEWOHNT: LazyLock<HashSet<String>> = LazyLock::new(|| {
    let text = include_str!("../../../../resources/interiors/einheiten.json");
    let alle: BTreeMap<String, Value> = serde_json::from_str(text).unwrap_or_default();
    let hat = |v: &Value| v.as_array().is_some_and(|a| !a.is_empty());
    (alle.into_iter().filter(|(_, v)| hat(v)))
        .map(|(m, _)| m)
        .collect()
});

/// What the inside of house `modell` is like, for its lift and its music: `laden` or `lokal`
/// (guests sit there), `wohnhaus` where stairs lead to flats, `dienst` for all other houses.
pub fn innen(modell: &str) -> Option<&'static str> {
    Some(match art(modell)? {
        Art::Wohnhaus => "wohnhaus",
        Art::Sonderbau => "dienst",
        Art::Laden if BEWOHNT.contains(ohne_ort(modell)) => "wohnhaus",
        Art::Laden if geschaeft(modell).is_some_and(|g| g.gaeste) => "lokal",
        Art::Laden => "laden",
    })
}

/// The kinds of business in alphabetical order of their ids.
pub fn geschaefte() -> &'static BTreeMap<String, Geschaeft> {
    &DATEI.geschaefte
}

/// `modell` without its place (`@x,z`) and without its business ([`mit_geschaeft`]).
pub fn ohne_ort(modell: &str) -> &str {
    modell.split(['@', '=']).next().unwrap_or(modell)
}
