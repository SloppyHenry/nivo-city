//! Godot binding of the instruments.

use godot::prelude::*;
use serde_json::json;

use super::noten::{self, STUECKE};
use super::ton::{self, Ton};

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct KlangNative;

#[godot_api]
impl KlangNative {
    #[func]
    fn rate() -> i64 {
        i64::from(ton::RATE)
    }

    /// First and last key of the board.
    #[func]
    fn range() -> Vector2i {
        Vector2i::new(ton::TIEFSTER, ton::HOECHSTER)
    }

    /// One key as 16 bit samples: `{"daten", "schleife"}`, `schleife` = first sample of the
    /// loop, -1 = none. `instrument`: "orgel" or "klavier". May run in a thread.
    #[func]
    fn tone(instrument: GString, note: i64, register: i64) -> VarDictionary {
        let t: Ton = if instrument.to_string() == "klavier" {
            ton::klavier(note as i32)
        } else {
            ton::orgel(note as i32, register.max(0) as usize)
        };
        let bytes: Vec<u8> = t.samples.iter().flat_map(|v| v.to_le_bytes()).collect();
        let mut out = VarDictionary::new();
        out.set("daten", &PackedByteArray::from(bytes.as_slice()));
        out.set("schleife", t.schleife.map_or(-1, |s| s as i64));
        out
    }

    /// Pieces for `instrument` as JSON: `[{"id", "titel", "komponist", "register"}]`.
    #[func]
    fn pieces(instrument: GString) -> GString {
        let wer = instrument.to_string();
        let list: Vec<_> = STUECKE
            .iter()
            .filter(|s| s.instrumente.contains(&wer))
            .map(|s| {
                json!({"id": s.id, "titel": s.titel, "komponist": s.komponist,
                    "register": s.register})
            })
            .collect();
        GString::from(&json!(list).to_string())
    }

    /// Tones of piece `id`, three numbers each: start (s), end (s), key.
    #[func]
    fn score(id: GString) -> PackedFloat32Array {
        let id = id.to_string();
        let list = STUECKE
            .iter()
            .find(|s| s.id == id)
            .and_then(|s| noten::ablauf(s).ok())
            .unwrap_or_default();
        let flat: Vec<f32> = list
            .iter()
            .flat_map(|k| [k.von, k.bis, k.note as f32])
            .collect();
        PackedFloat32Array::from(flat.as_slice())
    }
}
