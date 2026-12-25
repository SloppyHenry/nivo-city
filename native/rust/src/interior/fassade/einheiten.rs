//! The homes of a house as the game numbers them (`flat_doors.gd`): on every storey their
//! box in the model and the direction in which one enters them.

use std::collections::BTreeMap;

use serde_json::Value;

use super::haus::{Haus, Raum};
use crate::interior::layout::Plan;

/// A pane without a room behind it belongs to a home this close (m).
const NAH: f64 = 3.0;
/// The same for the boxes of a generated plan, which fill the whole storey.
const NAH_ERZEUGT: f64 = 0.3;

#[derive(Clone, Debug, PartialEq)]
pub struct Einheit {
    /// Number on the storey, 0 = the whole house.
    pub nr: i64,
    /// Unit of the model (extra `raeume`), "" in generated plans and whole houses.
    pub name: String,
    /// Direction in x and z from the door into the home.
    pub rein: [f64; 2],
    /// x0, z0, x1, z1 of all its rooms.
    pub kasten: [f64; 4],
}

impl Einheit {
    /// Axes of the home's plan in the model (x, z): along the door wall, and inward.
    pub fn achsen(&self) -> [[f64; 2]; 2] {
        let [x, z] = self.rein;
        [[z, -x], [x, z]]
    }

    /// From where to where the box reaches along `achse`.
    pub fn strecke(&self, achse: [f64; 2]) -> [f64; 2] {
        let [x0, z0, x1, z1] = self.kasten;
        let ecken = [[x0, z0], [x1, z0], [x0, z1], [x1, z1]];
        let lage = ecken.map(|e| e[0] * achse[0] + e[1] * achse[1]);
        lage.iter()
            .fold([f64::INFINITY, f64::NEG_INFINITY], |[a, b], v| {
                [a.min(*v), b.max(*v)]
            })
    }

    fn abstand(&self, p: [f64; 2]) -> f64 {
        abstand(self.kasten, p)
    }
}

fn abstand([x0, z0, x1, z1]: [f64; 4], [x, z]: [f64; 2]) -> f64 {
    let dx = (x0 - x).max(x - x1).max(0.0);
    let dz = (z0 - z).max(z - z1).max(0.0);
    dx.hypot(dz)
}

fn huelle(a: [f64; 4], b: [f64; 4]) -> [f64; 4] {
    [
        a[0].min(b[0]),
        a[1].min(b[1]),
        a[2].max(b[2]),
        a[3].max(b[3]),
    ]
}

/// Entry of a house in `gebaeude.json`, as far as its homes depend on it.
pub struct Art {
    ganz: bool,
    /// Outline of a generated plan.
    rect: Option<[f64; 4]>,
    /// Outward direction of the street door in x and z.
    tuer: [f64; 2],
}

impl Art {
    pub fn lesen(v: &Value) -> Art {
        let zahl = |v: &Value| v.as_f64().unwrap_or(0.0);
        let r = &v["rect"];
        let tuer = &v["tueren"][0]["richtung"];
        Art {
            ganz: v["ganz"].as_bool().unwrap_or(false),
            rect: (v["erzeugt"].as_bool() == Some(true)).then(|| [0, 1, 2, 3].map(|i| zahl(&r[i]))),
            tuer: [zahl(&tuer[0]), zahl(&tuer[1])],
        }
    }
}

/// All homes on storey `etage`. `umriss`: outline of the storey if the building steps back
/// there; the homes of a generated plan share it like the whole one.
pub fn einheiten(haus: &Haus, art: &Art, etage: usize, umriss: Option<[f64; 4]>) -> Vec<Einheit> {
    if art.ganz {
        return ganzes(haus, art, etage).into_iter().collect();
    }
    if etage == 0 {
        return Vec::new();
    }
    match art.rect {
        Some(rect) => erzeugt(rect, umriss.unwrap_or(rect), (haus.boeden.len(), etage)),
        None => gebaute(haus, etage),
    }
}

fn ganzes(haus: &Haus, art: &Art, etage: usize) -> Option<Einheit> {
    let raeume = haus.raeume.iter().filter(|r| r.etage == etage);
    Some(Einheit {
        nr: 0,
        name: String::new(),
        rein: art.tuer.map(|v| -v),
        kasten: raeume.map(|r| r.rect).reduce(huelle)?,
    })
}

fn erzeugt(rect: [f64; 4], umriss: [f64; 4], (etagen, etage): (usize, usize)) -> Vec<Einheit> {
    let plan = Plan {
        rect,
        door_x: 0.0,
        floors: etagen as i64,
        height: 3.0,
    };
    let units = plan.units(etage as i64);
    let auf = |v: f64, k: usize| {
        let anteil = (v - rect[k]) / (rect[k + 2] - rect[k]).max(0.1);
        umriss[k] + anteil * (umriss[k + 2] - umriss[k])
    };
    units
        .iter()
        .map(|u| {
            let ([x, z], halb) = (u.pos, u.width * 0.5);
            let aussen = x + u.inward[0] * u.depth;
            let kasten = if u.inward[0] == 0.0 {
                rect
            } else {
                [x.min(aussen), z - halb, x.max(aussen), z + halb]
            };
            Einheit {
                nr: u.nr,
                name: String::new(),
                rein: u.inward,
                kasten: [0, 1, 2, 3].map(|i| auf(kasten[i], i % 2)),
            }
        })
        .collect()
}

/// Rooms on the hallway that belong to nobody's home.
const GEMEINSAM: [&str; 3] = ["flur", "treppenhaus", "lager"];
/// The hallway and a room of a unit share a wall: gap and least length (m).
const WANDSTAERKE: f64 = 0.6;
const WAND_MIN: f64 = 0.7;
/// A niche of a room counts less than its real walls.
const NISCHE: f64 = 0.5;

/// Length of the wall between hallway `flur` and room `r`, and the direction through it.
/// `quer`: a wall at the side of the hallway (x), else front or back (z).
fn wand(flur: [f64; 4], raum: &Raum, quer: bool) -> Option<(f64, [f64; 2])> {
    let r = raum.rect;
    let (tief, lang) = if quer { (0, 1) } else { (1, 0) };
    let rein = if (r[tief + 2] - flur[tief]).abs() < WANDSTAERKE {
        -1.0
    } else if (r[tief] - flur[tief + 2]).abs() < WANDSTAERKE {
        1.0
    } else {
        return None;
    };
    let laenge = r[lang + 2].min(flur[lang + 2]) - r[lang].max(flur[lang]);
    let richtung = if quer { [rein, 0.0] } else { [0.0, rein] };
    let zaehlt = if raum.nische { NISCHE } else { 1.0 };
    (laenge >= WAND_MIN).then_some((laenge * zaehlt, richtung))
}

/// Homes of an authored storey: like `HomeDoors.unit_doors`, every unit is entered from the
/// hallway its rooms share the longest wall with; numbered by name.
fn gebaute(haus: &Haus, etage: usize) -> Vec<Einheit> {
    let hier: Vec<&Raum> = haus.raeume.iter().filter(|r| r.etage == etage).collect();
    let mut beste: BTreeMap<&str, (f64, [f64; 2])> = BTreeMap::new();
    for flur in hier.iter().filter(|r| r.typ == "flur") {
        for r in hier
            .iter()
            .filter(|r| !GEMEINSAM.contains(&r.typ.as_str()) && !r.einheit.is_empty())
        {
            for (laenge, rein) in [false, true]
                .into_iter()
                .filter_map(|quer| wand(flur.rect, r, quer))
            {
                let bisher = beste.get(r.einheit.as_str()).map_or(0.0, |b| b.0);
                if laenge > bisher {
                    beste.insert(&r.einheit, (laenge, rein));
                }
            }
        }
    }
    beste
        .into_iter()
        .enumerate()
        .filter_map(|(i, (name, (_, rein)))| {
            let raeume = hier.iter().filter(|r| r.einheit == name);
            Some(Einheit {
                nr: i as i64 + 1,
                name: name.to_string(),
                rein,
                kasten: raeume.map(|r| r.rect).reduce(huelle)?,
            })
        })
        .collect()
}

/// The home behind point `p` just inside the facade: that of the room there, else the
/// closest one. None behind hallways, stairs and shops.
pub fn dahinter<'a>(
    haus: &Haus,
    art: &Art,
    liste: &'a [Einheit],
    p: [f64; 3],
) -> Option<&'a Einheit> {
    let ort = [p[0], p[2]];
    if art.ganz {
        return liste.first();
    }
    if art.rect.is_some() {
        let r = liste.iter().map(|e| e.kasten).reduce(huelle)?;
        let ort = [ort[0].clamp(r[0], r[2]), ort[1].clamp(r[1], r[3])];
        return liste
            .iter()
            .min_by(|a, b| a.abstand(ort).total_cmp(&b.abstand(ort)))
            .filter(|e| e.abstand(ort) <= NAH_ERZEUGT);
    }
    if let Some(r) = haus.raum(p, 0.15) {
        return liste.iter().find(|e| e.name == r.einheit);
    }
    let etage = haus.etage(p[1]);
    let nah = haus.raeume.iter().filter(|r| r.etage == etage);
    let r = nah.min_by(|a, b| abstand(a.rect, ort).total_cmp(&abstand(b.rect, ort)))?;
    (abstand(r.rect, ort) <= NAH)
        .then(|| liste.iter().find(|e| e.name == r.einheit))
        .flatten()
}
