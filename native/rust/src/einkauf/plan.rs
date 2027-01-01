//! The floor plan of a shop: shelves with compartments, tills, fitting rooms, baskets.
//! A house furnished in the model brings its own (`laden_json`), every other sales room is
//! furnished by `moeblierung.rs`.

use std::collections::HashMap;
use std::sync::{LazyLock, Mutex, PoisonError};

use serde::{Deserialize, Serialize};

use super::raum;
use super::{ausstattung, moeblierung};
use crate::leben::geschaeft::{Art, Ware};

/// A compartment holds one ware.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
pub struct Fach {
    /// Middle of the standing area; `y` above the floor of the model.
    pub x: f64,
    pub y: f64,
    pub z: f64,
    /// Where the goods look to (the customer).
    pub grad: f64,
    pub breite: f64,
    pub tiefe: f64,
    pub hoehe: f64,
    /// `fach`, `schuette`, `haken`, `stange`, `flach`, `puppe` or `schau` (a piece of
    /// furniture on show that is delivered).
    pub art: String,
    /// Tilt of the shelf board to the front in degrees.
    #[serde(default)]
    pub neig: f64,
    pub ware: String,
    /// Behind or in the counter: the staff hands it over.
    #[serde(default)]
    pub bedient: bool,
    /// Pieces that fit in.
    #[serde(default)]
    pub platz: usize,
}

/// A piece of shop furniture the game builds itself; `boeden` are the heights of its boards.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
pub struct Moebel {
    pub form: String,
    pub x: f64,
    pub z: f64,
    pub grad: f64,
    pub b: f64,
    pub t: f64,
    pub h: f64,
    #[serde(default)]
    pub boeden: Vec<f64>,
}

/// Standing point: x, z and where the figure looks (degrees).
pub type Punkt = [f64; 3];

/// A till.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
pub struct Kasse {
    /// `band`, `theke` or `sb` (self-service).
    pub art: String,
    pub x: f64,
    pub z: f64,
    pub grad: f64,
    pub kunde: Punkt,
    pub personal: Option<Punkt>,
}

/// A furniture model of the game: where its origin stands and how it is turned.
#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
pub struct Ort {
    pub teil: String,
    pub x: f64,
    pub y: f64,
    pub z: f64,
    pub grad: f64,
}

#[derive(Clone, Debug, Deserialize, Serialize, PartialEq)]
pub struct Plan {
    /// Kind of shop.
    pub art: String,
    /// Sales area x0, z0, x1, z1.
    pub raum: [f64; 4],
    pub boden: f64,
    pub tuer: [f64; 3],
    pub moebel: Vec<Moebel>,
    pub faecher: Vec<Fach>,
    pub kassen: Vec<Kasse>,
    pub kabinen: Vec<Punkt>,
    pub koerbe: Vec<Punkt>,
    /// Furniture models of a room furnished for its business.
    #[serde(default)]
    pub orte: Vec<Ort>,
    /// Cushions on them: x, y, z and where one looks.
    #[serde(default)]
    pub sitze: Vec<[f64; 4]>,
    /// Further rooms of the shop.
    #[serde(default)]
    pub weitere: Vec<[f64; 4]>,
}

impl Plan {
    /// Whether (x, z) lies in the sales area or at most `rand` beside it.
    pub fn drin(&self, x: f64, z: f64, rand: f64) -> bool {
        std::iter::once(&self.raum)
            .chain(&self.weitere)
            .any(|&[x0, z0, x1, z1]| {
                x >= x0 - rand && x <= x1 + rand && z >= z0 - rand && z <= z1 + rand
            })
    }
}

/// The room of `modell` ("group/name", "=business" where the map or the place chose another
/// one) furnished for its business,
/// also for one that sells nothing yet; none in a house that keeps the furniture of its model.
pub fn nach_wahl(modell: &str, art: Option<&Art>) -> Option<Plan> {
    // Hundreds of houses share a few plans, and finding room for everything takes a while.
    static FERTIG: LazyLock<Mutex<HashMap<String, Plan>>> = LazyLock::new(Mutex::default);
    let geschaeft = crate::hausart::geschaeft_id(modell)?;
    let waren = &crate::hausart::geschaefte()[geschaeft].waren;
    if art.is_some_and(|a| a.id != *waren) {
        return None;
    }
    let raum = raum(modell).filter(|r| r.neu)?;
    let liste = super::moebelliste::liste(geschaeft)?;
    let haus = crate::hausart::ohne_ort(modell);
    let key = format!("{haus}={geschaeft}/{}", art.map_or("", |a| &a.id));
    let mut fertig = FERTIG.lock().unwrap_or_else(PoisonError::into_inner);
    let neu = || ausstattung::einrichten(raum, liste, art);
    Some(fertig.entry(key).or_insert_with(neu).clone())
}

/// The plan of a shop of kind `art` in the house `modell`; none without a sales room or for a
/// kind that sells at a counter only. With its business ("group/name=business") a room that
/// follows the map is furnished for exactly that.
pub fn plan(modell: &str, art: &Art) -> Option<Plan> {
    if let Some(p) = nach_wahl(modell, Some(art)) {
        return Some(p);
    }
    if !art.begehbar() {
        return None;
    }
    let raum = raum(modell)?;
    let mut plan = match raum.plaene.iter().find(|p| p.art == art.id) {
        Some(p) => p.clone(),
        None => moeblierung::einrichten(raum, art),
    };
    ersetzen(&mut plan, art);
    plan.faecher
        .retain(|f| ware(art, &f.ware).is_some() && f.breite > 0.0);
    for f in &mut plan.faecher {
        f.platz = super::auslage::lagen(f).len();
    }
    plan.faecher.retain(|f| f.platz > 0);
    ergaenzen(&mut plan, art);
    Some(plan)
}

/// A house may name goods this shop does not sell (yet): their compartments show what lies
/// nearest, so no shelf stays empty.
fn ersetzen(plan: &mut Plan, art: &Art) {
    let (da, fremd): (Vec<&mut Fach>, Vec<&mut Fach>) = plan
        .faecher
        .iter_mut()
        .partition(|f| ware(art, &f.ware).is_some());
    for f in fremd {
        let weit = |a: &Fach| (a.x - f.x).powi(2) + (a.y - f.y).powi(2) + (a.z - f.z).powi(2);
        let nah = da
            .iter()
            .filter(|a| a.art == f.art)
            .min_by(|a, b| weit(a).total_cmp(&weit(b)));
        if let Some(n) = nah {
            f.ware.clone_from(&n.ware);
        }
    }
}

/// Compartments a ware must have before goods of another group may take one.
const REICHLICH: usize = 4;

/// Goods the furnished house does not name (yet) take over compartments of a ware of the same
/// group that has several, or of the most common ware, so the shop shows its whole range.
fn ergaenzen(plan: &mut Plan, art: &Art) {
    let zahl = |p: &Plan, id: &str| p.faecher.iter().filter(|f| f.ware == id).count();
    for neu in &art.sortiment {
        if neu.gruppe.is_empty() || zahl(plan, &neu.id) > 0 {
            continue;
        }
        let gleich = |w: &&Ware| w.gruppe == neu.gruppe && zahl(plan, &w.id) > 1;
        let viel = |w: &&Ware| zahl(plan, &w.id) >= REICHLICH;
        let am_meisten = |w: &&Ware| zahl(plan, &w.id);
        let alle = || art.sortiment.iter();
        let voll = (alle().filter(gleich).max_by_key(am_meisten))
            .or_else(|| alle().filter(viel).max_by_key(am_meisten));
        let Some(voll) = voll else { continue };
        let mut faecher = plan.faecher.iter_mut().filter(|f| f.ware == voll.id);
        if let Some(f) = faecher.next_back() {
            let probe = Fach {
                ware: neu.id.clone(),
                ..f.clone()
            };
            let platz = super::auslage::lagen(&probe).len();
            if platz > 0 {
                *f = Fach { platz, ..probe };
            }
        }
    }
}

pub fn ware<'a>(art: &'a Art, id: &str) -> Option<&'a Ware> {
    art.sortiment.iter().find(|w| w.id == id)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::leben::geschaeft::{AUTOMAT, art};
    use crate::leben::geschaeft_ort::{Gebaeude, verteilen};

    const HAUS: &str = "altstadt/haus_baecker";

    /// The model of the bakery names more goods than the game has: no shelf stays empty.
    #[test]
    fn furnished_shelves_are_full() {
        let p = plan(HAUS, art("baeckerei").unwrap()).unwrap();
        let im_modell = &raum(HAUS).unwrap().plaene[0].faecher;
        assert_eq!(p.faecher.len(), im_modell.len());
    }

    /// A house furnished as a bakery stays one: no other kind puts shelves between its furniture.
    #[test]
    fn furnished_shops_take_no_other_kind() {
        let haus = |i: u32| Gebaeude {
            modell: HAUS.into(),
            x: f64::from(i) * 30.0,
            z: 0.0,
            ox: 0.0,
            oz: 1.0,
            breite: 1.2,
        };
        let g: Vec<Gebaeude> = (0..12).map(haus).collect();
        for o in verteilen(&g) {
            assert!([AUTOMAT, "baeckerei"].contains(&o.art.as_str()), "{}", o.id);
        }
    }

    /// Kinds a house is furnished as are kinds of the game, and their plan is the house's own.
    #[test]
    fn furnished_houses_sell_from_their_own_shelves() {
        for (modell, raum) in crate::einkauf::raeume() {
            for eigen in &raum.plaene {
                let a = art(&eigen.art).unwrap_or_else(|| panic!("{modell}: {}", eigen.art));
                let p = plan(modell, a).unwrap();
                assert!(
                    p.moebel.is_empty(),
                    "{modell}: shelves on top of its furniture"
                );
                assert_eq!(p.faecher.len(), eigen.faecher.len(), "{modell}");
            }
        }
    }
}
