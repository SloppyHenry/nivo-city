//! Godot interface of the window check and of the table of facade windows.

use std::path::Path;

use godot::prelude::*;

use super::einheiten::{self, Art};
use super::haus::Haus;
use super::lauf::{self, Stand};

/// Static interface (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct FacadeNative;

fn liste(zeilen: &[String]) -> PackedStringArray {
    zeilen.iter().map(|z| GString::from(z.as_str())).collect()
}

#[godot_api]
impl FacadeNative {
    /// Compares the windows of the houses `models` (`group/model`, GLB files in the real
    /// folder `folder`) inside and outside. `known`: text of the list of known defects,
    /// `table`: text of the table of facade windows, kept for the houses
    /// `homes` (JSON: model -> entry in `gebaeude.json`). Returns
    /// {errors, hints, slow (longest houses): PackedStringArray, measured (new or changed
    /// models): int, known, table: String (new text of both files)}.
    #[func]
    fn check(
        folder: GString,
        models: PackedStringArray,
        homes: GString,
        known: GString,
        table: GString,
    ) -> VarDictionary {
        let texte = |a: &PackedStringArray| -> Vec<String> {
            a.as_slice().iter().map(GString::to_string).collect()
        };
        let e = lauf::pruefen(
            Path::new(&folder.to_string()),
            &texte(&models),
            &serde_json::from_str(&homes.to_string()).unwrap_or_default(),
            &Stand {
                bekannt: &known.to_string(),
                tabelle: &table.to_string(),
            },
        );
        let langsam: Vec<String> = e
            .langsam
            .iter()
            .map(|(m, s)| format!("{m} {s:.1} s"))
            .collect();
        vdict! {
            "errors" => &liste(&e.fehler),
            "hints" => &liste(&e.hinweise),
            "measured" => e.gemessen as i64,
            "slow" => &liste(&langsam),
            "known" => &GString::from(e.bekannt.as_str()),
            "table" => &GString::from(e.tabelle.as_str()),
        }
    }

    /// The homes of the authored house in the file `model` on storey `storey` as the table
    /// numbers them: Array of {nr, einheit, rein: Vector3}; `entry`: its `gebaeude.json`
    /// entry as JSON.
    #[func]
    fn homes(model: GString, entry: GString, storey: i64) -> VarArray {
        let art = Art::lesen(&serde_json::from_str(&entry.to_string()).unwrap_or_default());
        let Some(haus) = std::fs::read(model.to_string())
            .ok()
            .and_then(|b| Haus::aus_datei(&b).ok())
        else {
            return VarArray::new();
        };
        einheiten::einheiten(&haus, &art, storey.max(0) as usize, None)
            .iter()
            .map(|e| {
                let rein = Vector3::new(e.rein[0] as f32, 0.0, e.rein[1] as f32);
                vdict! { "nr" => e.nr, "einheit" => e.name.as_str(), "rein" => rein }.to_variant()
            })
            .collect()
    }
}
