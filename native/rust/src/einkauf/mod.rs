//! Shopping without a menu: the floor plan of every shop (`plan.rs`), how the goods stand on
//! its shelves (`auslage.rs`) and the live state on the server (`laden.rs`, `kunde.rs`).
//!
//! Plans depend only on the house model and the kind of shop, so server and clients compute
//! the same one. Lengths are metres in the model's frame (Godot: x, y up, front at -z), angles
//! degrees counterclockwise from above, 0 = facing -z. What is sold and for how much is
//! decided in `leben/geschaeft.rs`. Data: `tools/dev/shop_rooms.py`.

mod ablauf;
mod absage;
pub mod auslage;
mod kassen;
pub mod kunde;
pub mod laden;
mod moeblierung;
mod node;
pub mod plan;
mod regale;
mod stellplan;
#[cfg(test)]
mod tests;
mod wege;

use std::collections::HashMap;
use std::sync::LazyLock;

use serde::{Deserialize, Serialize};

/// Sales room of a house.
#[derive(Clone, Debug, Deserialize)]
pub struct Raum {
    /// x0, z0 (front), x1, z1.
    pub raum: [f64; 4],
    /// Height of the floor.
    pub boden: f64,
    /// Shop door: x, z, width.
    pub tuer: [f64; 3],
    /// The interior is one piece (a house without an elevator).
    pub ganz: bool,
    /// Plans of a house that was furnished in the model.
    #[serde(default)]
    pub plaene: Vec<plan::Plan>,
}

/// Size of a ware on the shelf and how its placeholder looks.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
pub struct Masse {
    /// `modell` (there is a GLB) or the placeholder shape.
    pub form: String,
    pub b: f64,
    pub t: f64,
    pub h: f64,
    /// How many may stand on top of each other.
    pub stapel: usize,
}

static RAEUME: LazyLock<HashMap<String, Raum>> = LazyLock::new(|| {
    serde_json::from_str(include_str!("raeume.json")).expect("raeume.json is checked by the tests")
});

static WAREN: LazyLock<HashMap<String, Masse>> = LazyLock::new(|| {
    serde_json::from_str(include_str!("waren.json")).expect("waren.json is checked by the tests")
});

/// The sales room of the house `modell` ("group/name").
pub fn raum(modell: &str) -> Option<&'static Raum> {
    RAEUME.get(modell)
}

/// All houses with a sales room.
pub fn raeume() -> impl Iterator<Item = (&'static String, &'static Raum)> {
    RAEUME.iter()
}

/// Size of the item `id` (records share one entry).
pub fn masse(id: &str) -> Masse {
    let key = if id.starts_with("platte_") {
        "platte"
    } else {
        id
    };
    WAREN.get(key).cloned().unwrap_or(Masse {
        form: "karton".into(),
        b: 0.16,
        t: 0.1,
        h: 0.16,
        stapel: 1,
    })
}
