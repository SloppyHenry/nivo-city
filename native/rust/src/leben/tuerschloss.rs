//! Locks of the doors people live behind: apartment doors, the street door of a home that is
//! sold whole, and in a shop house the door to the stairs. Shops and the stairwells of apartment
//! houses have no lock and are not asked here.
//!
//! A door is open for its owner unless a tenant lives there, for whoever may visit the owner, while the home is for sale
//! (viewing), and for a while after somebody opened it ([`oeffnen`]): a resident for one
//! visitor, or everybody once the lock is broken. An open door lets in, it gives no other right.
//! Only opened doors are stored; everything else follows from the address and who owns it.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use serde_json::Value;

use super::eigentum::{LEER, SELBST};
use super::umzug::gleiches_haus;
use crate::hausart;
use crate::interior::wohnung::{self, Adresse};

/// Most visitors one door is open for at the same time.
const MAX_EINLASS: usize = 32;

/// What was opened at one door (Unix seconds).
#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Tuer {
    /// Player → until then the door is open for them.
    pub einlass: BTreeMap<String, i64>,
    /// Until then the lock is broken: open for everybody.
    pub kaputt_bis: i64,
}

/// Address → its door; only doors that are open at the moment.
pub type Tueren = BTreeMap<String, Tuer>;

/// An apartment of a player, as in `FlatDesk.sold_in`.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Verkauft {
    pub besitzer_id: String,
    /// See `eigentum.rs`; a tenant decides for themselves who comes in.
    pub stand: String,
    /// The asking player may visit the owner (`einrichtung_besuch.rs`).
    pub darf: bool,
}

impl Verkauft {
    fn ohne_mieter(&self) -> bool {
        [SELBST, LEER].contains(&self.stand.as_str())
    }
}

/// Who asks for the doors of which house.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(default)]
pub struct Frage {
    pub haus: String,
    /// Doors per floor, or minus the storeys of a whole house (`einheiten.json`).
    pub zaehlung: Vec<i64>,
    pub verkauft: BTreeMap<String, Verkauft>,
    pub spieler: String,
    /// House the player lives in, "" without one.
    pub heim: String,
    /// The player may visit somebody who lives in this house.
    pub gast: bool,
    pub jetzt: i64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Grund {
    Eigen,
    Besichtigen,
    Eingelassen,
    Aufgebrochen,
    Verschlossen,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Urteil {
    pub offen: bool,
    pub grund: Grund,
    /// Shuts again then; 0 = stays as it is.
    pub bis: i64,
}

/// The locked doors of a house and when the first open one shuts again (0 = none).
#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Haustueren {
    pub zu: Vec<String>,
    pub bis: i64,
}

/// Whether the door `a` is open for the player of `f`.
pub fn urteil(tueren: &Tueren, a: &Adresse, f: &Frage) -> Urteil {
    let (grund, bis) = grund(tueren, a, f);
    Urteil {
        offen: grund != Grund::Verschlossen,
        grund,
        bis,
    }
}

fn grund(tueren: &Tueren, a: &Adresse, f: &Frage) -> (Grund, i64) {
    let adresse = a.text();
    let verkauft = f.verkauft.get(&adresse);
    let eigen = verkauft.is_some_and(|v| v.besitzer_id == f.spieler && v.ohne_mieter());
    if eigen || a.ganz() && gleiches_haus(&f.heim, &a.haus) {
        return (Grund::Eigen, 0);
    }
    let besuch = match verkauft {
        Some(v) => v.darf && v.ohne_mieter(),
        None => a.ganz() && f.gast,
    };
    if besuch {
        return (Grund::Eingelassen, 0);
    }
    if verkauft.is_none() && hausart::hat_wohnungen(&a.haus) && wohnung::eigner(a).zu_verkaufen() {
        return (Grund::Besichtigen, 0);
    }
    let Some(tuer) = tueren.get(&adresse) else {
        return (Grund::Verschlossen, 0);
    };
    if f.jetzt < tuer.kaputt_bis {
        return (Grund::Aufgebrochen, tuer.kaputt_bis);
    }
    match tuer.einlass.get(&f.spieler) {
        Some(&bis) if f.jetzt < bis => (Grund::Eingelassen, bis),
        _ => (Grund::Verschlossen, 0),
    }
}

/// All doors with a lock in the house of `f`.
fn adressen(f: &Frage) -> Vec<Adresse> {
    let eine = |stock: usize, nr: i64| wohnung::adresse(&format!("{}#{stock}.{nr}", f.haus));
    match f.zaehlung.as_slice() {
        [n @ ..=-1] => eine(0, n.saturating_neg()).into_iter().collect(),
        reihe => (reihe.iter().enumerate())
            .flat_map(|(stock, n)| (1..=(*n).min(99)).filter_map(move |nr| eine(stock, nr)))
            .collect(),
    }
}

/// The locked doors of the house of `f`.
pub fn verschlossen(tueren: &Tueren, f: &Frage) -> Haustueren {
    let mut out = Haustueren::default();
    for a in adressen(f) {
        let u = urteil(tueren, &a, f);
        if !u.offen {
            out.zu.push(a.text());
        } else if u.bis > 0 && (out.bis == 0 || u.bis < out.bis) {
            out.bis = u.bis;
        }
    }
    out
}

/// The stored doors. Godot writes every number as a float; what is broken is left out.
pub fn lesen(v: &Value) -> Tueren {
    let ende = |v: &Value| v.as_f64().filter(|f| f.is_finite()).map(|f| f as i64);
    let tuer = |v: &Value| Tuer {
        einlass: (v["einlass"].as_object().into_iter().flatten())
            .filter_map(|(spieler, bis)| Some((spieler.clone(), ende(bis)?)))
            .collect(),
        kaputt_bis: ende(&v["kaputt_bis"]).unwrap_or(0),
    };
    (v.as_object().into_iter().flatten())
        .map(|(adresse, v)| (adresse.clone(), tuer(v)))
        .collect()
}

/// Forgets what has shut again by `jetzt`.
pub fn aufraeumen(tueren: &mut Tueren, jetzt: i64) {
    tueren.retain(|adresse, t| {
        t.einlass.retain(|_, bis| jetzt < *bis);
        let offen = jetzt < t.kaputt_bis || !t.einlass.is_empty();
        offen && wohnung::adresse(adresse).is_some()
    });
}

/// Opens the door `adresse` until `bis`: for `spieler`, or with "" for everybody because the
/// lock is broken. An earlier end never shortens a later one. False if there is no such door.
pub fn oeffnen(tueren: &mut Tueren, adresse: &str, spieler: &str, jetzt: i64, bis: i64) -> bool {
    aufraeumen(tueren, jetzt);
    let Some(a) = wohnung::adresse(adresse).filter(|_| jetzt < bis) else {
        return false;
    };
    let text = a.text();
    let voll = |t: &Tuer| t.einlass.len() >= MAX_EINLASS && !t.einlass.contains_key(spieler);
    if !spieler.is_empty() && tueren.get(&text).is_some_and(voll) {
        return false;
    }
    let tuer = tueren.entry(text).or_default();
    let ende = if spieler.is_empty() {
        &mut tuer.kaputt_bis
    } else {
        tuer.einlass.entry(spieler.to_string()).or_default()
    };
    *ende = bis.max(*ende);
    true
}
