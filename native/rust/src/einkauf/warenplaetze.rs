//! Fills the compartments of furniture models with the goods of a shop.

use std::collections::BTreeMap;

use super::auslage::lagen;
use super::masse;
use super::plan::Fach;
use crate::leben::geschaeft::{Art, Ware};

fn passt(w: &Ware, f: &Fach) -> bool {
    let haengt = ["stange", "haken"].contains(&f.art.as_str());
    if w.art == "kleidung" || haengt {
        return haengt == (w.art == "kleidung");
    }
    let m = masse(&w.id);
    m.b <= f.breite + 0.01
        && m.t <= f.tiefe + 0.01
        && (f.art == "schuette" || m.h <= f.hoehe + 0.01)
}

/// Fills the compartments (`ware` = the group they are made for) with goods that fit in: of
/// that group if the shop has it, always the one that is rarest so far.
pub(super) fn fuellen(faecher: &mut Vec<Fach>, art: &Art) {
    let mut zahl: BTreeMap<&str, usize> = BTreeMap::new();
    for f in faecher.iter_mut().filter(|f| f.art != "schau") {
        let gruppe = std::mem::take(&mut f.ware);
        let da: Vec<&Ware> = (art.sortiment.iter())
            .filter(|w| w.art != "moebel" && passt(w, f))
            .collect();
        let eigen: Vec<&Ware> = (da.iter().copied())
            .filter(|w| !gruppe.is_empty() && w.gruppe == gruppe)
            .collect();
        let wahl = if eigen.is_empty() { da } else { eigen };
        let Some(w) = wahl
            .into_iter()
            .min_by_key(|w| zahl.get(w.id.as_str()).copied())
        else {
            continue;
        };
        *zahl.entry(&w.id).or_default() += 1;
        f.ware.clone_from(&w.id);
        f.platz = lagen(f).len();
    }
    faecher.retain(|f| !f.ware.is_empty());
}
