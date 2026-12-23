//! Godot interface of the window check and of the table of facade windows.

use std::path::Path;

use godot::prelude::*;

use super::lauf::{self, Stand};
use super::tabelle;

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
    /// `table`: text of the table of facade windows, kept for the models `homes`. Returns
    /// {errors, hints, slow (longest houses): PackedStringArray, measured (new or changed
    /// models): int, known, table: String (new text of both files)}.
    #[func]
    fn check(
        folder: GString,
        models: PackedStringArray,
        homes: PackedStringArray,
        known: GString,
        table: GString,
    ) -> VarDictionary {
        let texte = |a: &PackedStringArray| -> Vec<String> {
            a.as_slice().iter().map(GString::to_string).collect()
        };
        let e = lauf::pruefen(
            Path::new(&folder.to_string()),
            &texte(&models),
            &texte(&homes).into_iter().collect(),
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

    /// Facade windows of the unit `unit` on storey `storey`, from left to right as seen from
    /// inside; `line`: the line of the model in the table as JSON. Each {n: Vector2 (outward,
    /// xz), pos: Vector2 (xz on the facade), sill, width, height, bars: Vector2i (upright,
    /// lying), door, arch}, model axes.
    #[func]
    fn unit_windows(line: GString, storey: i64, unit: GString) -> VarArray {
        let zeile = serde_json::from_str(&line.to_string()).unwrap_or_default();
        let v2 = |v: [f64; 2]| Vector2::new(v[0] as f32, v[1] as f32);
        tabelle::fenster(&zeile, storey.max(0) as usize, &unit.to_string())
            .iter()
            .map(|w| {
                vdict! {
                    "n" => v2(w.n),
                    "pos" => v2(w.ort),
                    "sill" => w.bruestung,
                    "width" => w.breite,
                    "height" => w.hoehe,
                    "bars" => Vector2i::new(w.sprossen[0] as i32, w.sprossen[1] as i32),
                    "door" => w.tuer,
                    "arch" => w.bogen,
                }
                .to_variant()
            })
            .collect()
    }
}
