//! Tuning parts with their own name and price (`tuning_teile.json`, tools/tuning/uebernehmen.py);
//! older parts are priced by the start of their id (`tuning.rs`).

use std::sync::OnceLock;

use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Teil {
    pub id: String,
    pub name_de: String,
    pub name_en: String,
    pub preis: i64,
    /// Cars it fits; empty = all of them.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub autos: Vec<String>,
}

pub fn teile() -> &'static [Teil] {
    static TEILE: OnceLock<Vec<Teil>> = OnceLock::new();
    TEILE.get_or_init(|| {
        serde_json::from_str(include_str!("tuning_teile.json")).expect("checked by the tests")
    })
}

pub(super) fn teil(id: &str) -> Option<&'static Teil> {
    teile().iter().find(|t| t.id == id)
}

/// Whether the part `id` fits car type `typ`; older parts are not checked.
pub(super) fn passt(id: &str, typ: &str) -> bool {
    teil(id).is_none_or(|t| t.autos.is_empty() || t.autos.iter().any(|a| a == typ))
}
