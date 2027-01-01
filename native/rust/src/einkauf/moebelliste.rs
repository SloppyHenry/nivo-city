//! Which furniture models a kind of business puts into its rooms (`ausstattung.json`), and the
//! outline, compartments and seats of each (`stuecke.json`, written by `tools/dev/shop_rooms.py`).

use std::collections::BTreeMap;
use std::sync::LazyLock;

use serde::Deserialize;

use super::plan::Punkt;

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub(super) struct Gruppe {
    pub tisch: String,
    pub stuhl: String,
    /// Chairs per table (2 or 4) and tables per room.
    pub plaetze: usize,
    pub zahl: usize,
}

/// Chairs in front of mirrors along the walls.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub(super) struct Spiegel {
    pub stuhl: String,
    pub spiegel: String,
    pub zahl: usize,
}

/// What a business puts into its rooms: names of furniture with the most pieces of it.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub(super) struct Liste {
    pub theke: String,
    #[serde(default)]
    pub hocker: Option<String>,
    #[serde(default)]
    pub wand: Vec<(String, usize)>,
    #[serde(default)]
    pub mitte: Vec<(String, usize)>,
    #[serde(default)]
    pub ecke: Vec<(String, usize)>,
    #[serde(default)]
    pub nische: Vec<(String, usize)>,
    #[serde(default)]
    pub tische: Vec<Gruppe>,
    #[serde(default)]
    pub spiegel: Option<Spiegel>,
    /// Pictures and signs with their height above the floor.
    #[serde(default)]
    pub bild: Vec<(String, f64)>,
    pub licht: String,
}

#[derive(Clone, Debug, Deserialize)]
pub(super) struct Platz {
    pub x: f64,
    pub y: f64,
    pub z: f64,
    pub grad: f64,
    pub breite: f64,
    pub tiefe: f64,
    pub hoehe: f64,
    pub art: String,
    pub neig: f64,
    pub gruppe: String,
}

/// A piece of furniture in its own frame, front at -z.
#[derive(Clone, Debug, Deserialize)]
pub(super) struct Stueck {
    /// x0, z0, x1, z1.
    pub rand: [f64; 4],
    pub unten: f64,
    pub hoehe: f64,
    #[serde(default)]
    pub platz: Vec<Platz>,
    #[serde(default)]
    pub kunde: Option<Punkt>,
    #[serde(default)]
    pub personal: Option<Punkt>,
    /// Cushions: x, y, z and where one looks.
    #[serde(default)]
    pub sitz: Vec<[f64; 4]>,
}

impl Stueck {
    pub fn breite(&self) -> f64 {
        self.rand[2] - self.rand[0]
    }

    pub fn tiefe(&self) -> f64 {
        self.rand[3] - self.rand[1]
    }
}

pub(super) static LISTEN: LazyLock<BTreeMap<String, Liste>> = LazyLock::new(|| {
    serde_json::from_str(include_str!("ausstattung.json"))
        .expect("ausstattung.json is checked by the tests")
});

pub(super) static STUECKE: LazyLock<BTreeMap<String, Stueck>> = LazyLock::new(|| {
    serde_json::from_str(include_str!("stuecke.json"))
        .expect("stuecke.json is checked by the tests")
});

/// The furniture of the kind of business `geschaeft` (`hausarten.json`).
pub(super) fn liste(geschaeft: &str) -> Option<&'static Liste> {
    LISTEN.get(geschaeft)
}
