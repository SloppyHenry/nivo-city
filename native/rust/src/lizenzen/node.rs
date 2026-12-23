//! Godot binding: JSON text in, JSON text out.

use godot::prelude::*;

use super::{Quellen, pruefen, register};

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct LizenzenNative;

#[godot_api]
impl LizenzenNative {
    /// Sections of the page "Mitwirkende & Lizenzen" as a JSON list; "" if `sources` is broken.
    #[func]
    fn register(sources: GString) -> GString {
        let q: Result<Quellen, _> = serde_json::from_str(&sources.to_string());
        let text = q
            .ok()
            .and_then(|q| serde_json::to_string(&register(&q)).ok());
        GString::from(&text.unwrap_or_default())
    }

    /// Missing or unusable credits in German; `files` as in [`pruefen`].
    #[func]
    fn problems(sources: GString, files: PackedStringArray) -> PackedStringArray {
        let files: Vec<String> = files.as_slice().iter().map(GString::to_string).collect();
        let found = match serde_json::from_str::<Quellen>(&sources.to_string()) {
            Ok(q) => pruefen(&q, &files),
            Err(e) => vec![format!("Quellen nicht lesbar: {e}")],
        };
        found.iter().map(GString::from).collect()
    }
}
