//! Pictures in frames: every frame piece shows one motif of its format. The motif belongs to
//! the piece ([`Stueck::motiv`]), is stored with it and can be changed for free.

use std::sync::OnceLock;

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use super::einrichtung::{Stueck, WohnungStand};

/// One picture (`assets/textures/bilder/<id>.png`).
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Motiv {
    pub id: String,
    pub name: String,
    /// `quer` (4:3), `hoch` (4:5) or `gross` (3:2).
    pub format: String,
    pub gruppe: String,
}

/// Frame pieces: (piece, format, motif it is sold with).
const RAHMEN: &[(&str, &str, &str)] = &[
    ("wandbild_billig", "quer", "pixel_tram"),
    ("wandbild_solide", "quer", "abendstadt"),
    ("wandbild_luxus", "gross", "neonfluss"),
    ("bild_poster_schrott", "hoch", "kassette"),
    ("bild_poster_neon", "hoch", "klaviertreppe"),
    ("gemaelde_landschaft", "quer", "bergsee"),
    ("gemaelde_abstrakt", "quer", "bauhaus"),
    ("gemaelde_luxus_triptychon", "gross", "birken"),
];

/// Group of pictures that are only hung by hand: no frame gets one by itself, so the pictures in
/// existing homes stay what they are.
const FUND: &str = "fund";

/// All motifs in the order the editor leafs through them.
pub fn motive() -> &'static [Motiv] {
    static ALLE: OnceLock<Vec<Motiv>> = OnceLock::new();
    ALLE.get_or_init(|| serde_json::from_str(include_str!("motive.json")).unwrap_or_default())
}

/// `{motive, rahmen: {piece: {format, motiv}}}` for the catalog of the game.
pub fn katalog() -> Value {
    let rahmen: serde_json::Map<String, Value> = RAHMEN
        .iter()
        .map(|(teil, format, start)| {
            (
                (*teil).to_string(),
                json!({"format": format, "motiv": start}),
            )
        })
        .collect();
    json!({"motive": motive(), "rahmen": rahmen})
}

fn rahmen(teil: &str) -> Option<(&'static str, &'static str)> {
    RAHMEN
        .iter()
        .find(|r| r.0 == teil)
        .map(|(_, format, start)| (*format, *start))
}

fn passt(teil: &str, id: &str) -> bool {
    let Some((format, _)) = rahmen(teil) else {
        return false;
    };
    motive().iter().any(|m| m.id == id && m.format == format)
}

/// The motif of a stored or requested piece; unknown ones and pieces without a frame give `""`.
pub(super) fn lesen(teil: &str, raw: Option<&Value>) -> String {
    raw.and_then(Value::as_str)
        .filter(|id| passt(teil, id))
        .unwrap_or_default()
        .to_string()
}

/// Gives every frame without a motif one: the motif it is sold with, or the next one of its
/// format that hangs nowhere in the home yet. Old homes get the same pictures at every start.
pub(super) fn fuellen(moebel: &mut [Stueck]) {
    for i in 0..moebel.len() {
        if !moebel[i].motiv.is_empty() {
            continue;
        }
        let Some((format, start)) = rahmen(&moebel[i].teil) else {
            continue;
        };
        let liste: Vec<&str> = motive()
            .iter()
            .filter(|m| m.format == format && m.gruppe != FUND)
            .map(|m| m.id.as_str())
            .collect();
        let ab = liste.iter().position(|id| *id == start).unwrap_or(0);
        let frei = (0..liste.len())
            .map(|k| liste[(ab + k) % liste.len()])
            .find(|id| !moebel.iter().any(|m| m.motiv == *id));
        moebel[i].motiv = frei.unwrap_or(start).to_string();
    }
}

/// `motiv` `{uid, motiv}`: hangs another picture into a frame.
pub(super) fn setzen(stand: &mut WohnungStand, a: &Value) -> Result<(), &'static str> {
    let text = |k: &str| a.get(k).and_then(Value::as_str).unwrap_or("");
    let m = stand
        .moebel
        .iter_mut()
        .find(|m| m.uid == text("uid"))
        .ok_or("Möbelstück nicht gefunden")?;
    if rahmen(&m.teil).is_none() {
        return Err("Das ist kein Bilderrahmen");
    }
    if !passt(&m.teil, text("motiv")) {
        return Err("Dieses Bild passt nicht in den Rahmen");
    }
    m.motiv = text("motiv").to_string();
    Ok(())
}
