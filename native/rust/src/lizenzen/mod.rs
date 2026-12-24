//! Credits and licences ("Mitwirkende & Lizenzen"): one register from the credit files, the
//! radio catalog, the engine and the Rust packages, plus the check that nothing is missing.
//!
//! GDScript reads the files (they lie in the game package) and shows the result
//! (`src/ui/licenses`). License texts are named by reference: `datei:<path>`,
//! `engine:<license>`, `rust:<number>` or `godot`.

mod node;
mod pruefung;
mod quellen;
mod sammeln;
#[cfg(test)]
mod tests;

use serde::de::{DeserializeOwned, Error};
use serde::{Deserialize, Deserializer, Serialize};
use std::collections::BTreeMap;

/// Contents of the source files as the game reads them; JSON files come as their text.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Quellen {
    pub credits_md: String,
    pub audio_toml: String,
    #[serde(deserialize_with = "aus_text")]
    pub katalog: Katalog,
    #[serde(deserialize_with = "aus_text")]
    pub rust: RustPakete,
    pub engine: Engine,
    /// Text of `LICENSE`.
    pub projekt: String,
}

fn aus_text<'de, D: Deserializer<'de>, T: DeserializeOwned>(d: D) -> Result<T, D::Error> {
    serde_json::from_str(&String::deserialize(d)?).map_err(D::Error::custom)
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Katalog {
    pub titel: Vec<Titel>,
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Titel {
    pub titel: String,
    pub kuenstler: String,
    pub lizenz: String,
    pub quelle: String,
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct RustPakete {
    pub pakete: Vec<Paket>,
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Paket {
    pub name: String,
    pub version: String,
    pub lizenz: String,
    pub urheber: String,
    pub quelle: String,
    pub texte: Vec<u32>,
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Engine {
    pub version: String,
    /// Names of the license texts the engine brings along.
    pub lizenzen: Vec<String>,
    pub teile: Vec<EngineTeil>,
}

#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct EngineTeil {
    pub name: String,
    pub urheber: Vec<String>,
    pub lizenz: String,
}

#[derive(Clone, Debug, Default, Serialize, PartialEq)]
pub struct Eintrag {
    pub werk: String,
    pub urheber: String,
    pub lizenz: String,
    pub lizenz_url: String,
    pub quelle: String,
    pub aenderungen: String,
    /// References to the license texts.
    pub texte: Vec<String>,
}

#[derive(Clone, Debug, Default, Serialize, PartialEq)]
pub struct Gruppe {
    pub titel: String,
    pub eintraege: Vec<Eintrag>,
}

#[derive(Clone, Debug, Default, Serialize, PartialEq)]
pub struct Abschnitt {
    pub id: &'static str,
    pub titel: &'static str,
    pub gruppen: Vec<Gruppe>,
}

pub use pruefung::pruefen;
pub use sammeln::register;

/// A license allowed for assets: short name, shown name, link to the text.
struct Lizenz {
    kurz: &'static str,
    name: &'static str,
    url: &'static str,
}

const LIZENZEN: [Lizenz; 7] = [
    Lizenz {
        kurz: "CC0",
        name: "CC0 1.0",
        url: "https://creativecommons.org/publicdomain/zero/1.0/",
    },
    Lizenz {
        kurz: "public-domain",
        name: "Gemeinfrei",
        url: "https://creativecommons.org/publicdomain/mark/1.0/",
    },
    Lizenz {
        kurz: "CC-BY-3.0",
        name: "CC BY 3.0",
        url: "https://creativecommons.org/licenses/by/3.0/",
    },
    Lizenz {
        kurz: "CC-BY-4.0",
        name: "CC BY 4.0",
        url: "https://creativecommons.org/licenses/by/4.0/",
    },
    Lizenz {
        kurz: "OFL-1.1",
        name: "SIL Open Font License 1.1",
        url: "https://openfontlicense.org/",
    },
    Lizenz {
        kurz: "BSD-3-Clause",
        name: "BSD-3-Clause",
        url: "https://opensource.org/license/bsd-3-clause",
    },
    Lizenz {
        kurz: "royalty-free",
        name: "Lizenzfrei nutzbar",
        url: "",
    },
];

/// Known license by short or shown name.
fn lizenz(name: &str) -> Option<&'static Lizenz> {
    LIZENZEN.iter().find(|l| l.kurz == name || l.name == name)
}

/// Groups in order of first appearance.
fn gruppieren(paare: impl IntoIterator<Item = (String, Eintrag)>) -> Vec<Gruppe> {
    let mut platz: BTreeMap<String, usize> = BTreeMap::new();
    let mut out: Vec<Gruppe> = Vec::new();
    for (titel, eintrag) in paare {
        let i = *platz.entry(titel.clone()).or_insert_with(|| {
            out.push(Gruppe {
                titel,
                eintraege: Vec::new(),
            });
            out.len() - 1
        });
        out[i].eintraege.push(eintrag);
    }
    out
}
