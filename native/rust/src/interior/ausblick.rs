//! The windows a home has on the facade of its building, from
//! `resources/interiors/fenster.json` (written by the window check, `fassade/tabelle.rs`).
//! Server and game read the same table, so an address alone gives the same plan everywhere.

use std::collections::BTreeMap;
use std::sync::OnceLock;

use serde_json::{Value, json};

use super::wohnung::{Adresse, Stil};

/// Outer walls of a home in the axes of its plan: the wall of the entrance door (z = 0),
/// x = width, z = depth, x = 0.
pub const VORN: usize = 0;
pub const RECHTS: usize = 1;
pub const HINTEN: usize = 2;
pub const LINKS: usize = 3;

/// One window as it looks on the facade. Its size is in clear storey heights of the
/// building, so it keeps its shape in a home of another height.
#[derive(Clone, Debug, PartialEq)]
pub struct Fassadenfenster {
    pub wand: usize,
    /// Left and right end as shares of the wall, in the direction of the plan's axis.
    pub anteil: [f64; 2],
    /// Lower edge above the floor.
    pub unten: f64,
    pub breite: f64,
    pub hoehe: f64,
    /// Upright and lying bars.
    pub sprossen: [usize; 2],
    /// Balcony door.
    pub tuer: bool,
    /// Arched or stepped top.
    pub bogen: bool,
    /// Colour of the frame: 0 light, 1 dark, 2 wood.
    pub rahmen: usize,
}

impl Fassadenfenster {
    pub fn json(&self) -> Value {
        json!([
            self.wand,
            self.anteil[0],
            self.anteil[1],
            self.unten,
            self.breite,
            self.hoehe,
            self.sprossen[0],
            self.sprossen[1],
            u8::from(self.tuer),
            u8::from(self.bogen),
            self.rahmen
        ])
    }

    fn lesen(v: &Value) -> Option<Fassadenfenster> {
        let z = |i: usize| v[i].as_f64();
        let n = |i: usize| z(i).map(|v| v as usize);
        Some(Fassadenfenster {
            wand: n(0)?,
            anteil: [z(1)?, z(2)?],
            unten: z(3)?,
            breite: z(4)?,
            hoehe: z(5)?,
            sprossen: [n(6)?, n(7)?],
            tuer: n(8)? > 0,
            bogen: n(9)? > 0,
            rahmen: n(10)?,
        })
    }
}

/// Number of a home on its storey (0 = the whole house) -> its windows.
type Etage = BTreeMap<i64, Vec<Fassadenfenster>>;

fn etagen(zeile: &Value) -> Vec<Etage> {
    let alle = zeile.as_array().map_or(&[][..], Vec::as_slice);
    let lesen = |e: &Value| -> Etage {
        e.as_object()
            .into_iter()
            .flatten()
            .filter_map(|(nr, w)| {
                let w = w.as_array()?.iter().filter_map(Fassadenfenster::lesen);
                Some((nr.parse().ok()?, w.collect()))
            })
            .collect()
    };
    // A number stands for an earlier storey that looks the same.
    alle.iter()
        .map(|e| match e.as_u64() {
            Some(gleich) => alle.get(gleich as usize).map(lesen).unwrap_or_default(),
            None => lesen(e),
        })
        .collect()
}

fn tabelle() -> &'static BTreeMap<String, Vec<Etage>> {
    static ALLE: OnceLock<BTreeMap<String, Vec<Etage>>> = OnceLock::new();
    ALLE.get_or_init(|| {
        let text = include_str!("../../../../resources/interiors/fenster.json");
        let v: Value = serde_json::from_str(text).unwrap_or_default();
        v.as_object()
            .into_iter()
            .flatten()
            .map(|(k, z)| (k.clone(), etagen(z)))
            .filter(|(_, e)| e.iter().any(|e| e.values().any(|w| !w.is_empty())))
            .collect()
    })
}

/// Place of a home in the table; none for buildings whose facade has no panes.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Ausblick {
    haus: &'static [Etage],
    stock: usize,
    nr: i64,
}

impl Ausblick {
    pub fn von(a: &Adresse) -> Option<Ausblick> {
        let modell = a.haus.split('@').next().unwrap_or("");
        Ausblick::im_modell(modell, a.stock, if a.ganz() { 0 } else { a.nr })
    }

    /// Home `nr` on storey `stock` of `modell`; `nr` 0: the whole house from there up.
    pub fn im_modell(modell: &str, stock: i64, nr: i64) -> Option<Ausblick> {
        Some(Ausblick {
            haus: tabelle().get(modell)?,
            stock: stock.max(0) as usize,
            nr,
        })
    }

    /// The windows on level `ebene` of the home.
    pub fn fenster(&self, ebene: usize) -> &'static [Fassadenfenster] {
        self.haus
            .get(self.stock + ebene)
            .and_then(|e| e.get(&self.nr))
            .map_or(&[], Vec::as_slice)
    }
}

/// Windows for the front and back wall of a house whose facade has no panes: `lang` is the
/// length of the wall inside, `licht` the clear height.
pub fn nach_stil(stil: Stil, lang: f64, licht: f64) -> Vec<Fassadenfenster> {
    let (bruestung, sturz, breit, abstand): (f64, f64, f64, f64) = match stil {
        Stil::Kammer => (1.1, 2.4, 1.1, 3.0),
        Stil::Altbau => (0.8, 3.0, 1.3, 2.3),
        Stil::Glas => (0.1, 3.0, 2.9, 3.4),
        _ => (0.8, 2.6, 1.6, 2.8),
    };
    let n = (lang / abstand).floor().max(1.0) as usize;
    let halb = breit * 0.5 / lang;
    (0..n * 2)
        .map(|i| {
            let mitte = ((i / 2) as f64 + 0.5) / n as f64;
            Fassadenfenster {
                wand: if i % 2 == 0 { VORN } else { HINTEN },
                anteil: [mitte - halb, mitte + halb],
                unten: bruestung / licht,
                breite: breit / licht,
                hoehe: (sturz - bruestung) / licht,
                sprossen: [0, 0],
                tuer: false,
                bogen: false,
                rahmen: 0,
            }
        })
        .collect()
}
