//! Wall pieces and windows: nothing but curtains hangs in front of a window. The windows of
//! a bought apartment come from the facade of its house (`interior/wandfenster.rs`) and may
//! change with it; pieces that cover one then move aside, on their wall if there is room,
//! else to another wall, else into the storage.

use super::einrichtung::{self as e, Stueck, WohnungStand};
use super::einrichtung_ort as ort;
use super::moebel_katalog::{self as kat, MoebelDef, RaumSpec};
use super::moebel_lager::{self as lager, Lager};
use super::wohnung_raum;

/// Steps of the search along a wall (m).
const SCHRITT: f64 = 0.1;
/// Turn of a piece on each wall.
const WAENDE: [(&str, i64); 4] = [("+z", 0), ("+x", 1), ("-z", 2), ("-x", 3)];

/// An opening in an outer wall in room coordinates: along the wall and in height.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Loch {
    pub wand: &'static str,
    pub lage: [f64; 2],
    pub hoehe: [f64; 2],
}

fn an_x(wand: &str) -> bool {
    wand.ends_with('x')
}

/// Does `m` hang in front of one of the openings?
pub fn verdeckt(loecher: &[Loch], m: &Stueck) -> bool {
    if m.wand.is_empty() || m.teil.starts_with("vorhang") {
        return false;
    }
    let Some(def) = kat::moebel_by_id(&m.teil) else {
        return false;
    };
    let mitte = if an_x(&m.wand) { m.z } else { m.x };
    let halb = def.breite * 0.5;
    loecher.iter().any(|l| {
        l.wand == m.wand
            && mitte + halb > l.lage[0] + 0.01
            && mitte - halb < l.lage[1] - 0.01
            && m.y + def.hoehe > l.hoehe[0] + 0.01
            && m.y < l.hoehe[1] - 0.01
    })
}

/// Did the last action hang something in front of a window? What hung there before may stay.
pub fn neu_verdeckt(vorher: &WohnungStand, stand: &WohnungStand) -> bool {
    let fenster = wohnung_raum::fenster(&stand.typ);
    let alt = |m: &Stueck| {
        let gleich = |a: &&Stueck| a.uid == m.uid;
        let a = vorher.moebel.iter().find(gleich);
        a.is_some_and(|a| (&a.wand, a.x, a.y, a.z) == (&m.wand, m.x, m.y, m.z))
    };
    !fenster.is_empty()
        && stand
            .moebel
            .iter()
            .any(|m| verdeckt(&fenster, m) && !alt(m))
}

/// The room a wall piece looks for a new spot in.
pub struct Raum {
    pub spec: RaumSpec,
    /// Inner walls and what else belongs to the room.
    pub sperren: wohnung_raum::Sperren,
    /// Windows and the entrance.
    pub loecher: Vec<Loch>,
}

impl Raum {
    pub fn von(typ: &str) -> Raum {
        let mut loecher = wohnung_raum::fenster(typ);
        loecher.extend(wohnung_raum::eingang(typ));
        Raum {
            spec: kat::raum(typ),
            sperren: wohnung_raum::sperren(typ),
            loecher,
        }
    }

    /// The free spot for wall piece `m` closest to where it hangs: on its wall, else on the
    /// others.
    pub fn haengen(&self, m: &Stueck, def: &MoebelDef, alle: &[Stueck]) -> Option<Stueck> {
        let eigene = WAENDE.iter().filter(|w| w.0 == m.wand);
        let andere = WAENDE.iter().filter(|w| w.0 != m.wand);
        eigene
            .chain(andere)
            .find_map(|&w| self.an_wand(m, def, alle, w))
    }

    fn an_wand(
        &self,
        m: &Stueck,
        def: &MoebelDef,
        alle: &[Stueck],
        (wand, rot): (&str, i64),
    ) -> Option<Stueck> {
        let laenge = if an_x(wand) {
            self.spec.tiefe
        } else {
            self.spec.breite
        };
        let rand = laenge * 0.5 - def.breite * 0.5;
        let mitte = match (wand == m.wand, an_x(wand)) {
            (false, _) => 0.0,
            (true, true) => m.z,
            (true, false) => m.x,
        };
        let n = (laenge / SCHRITT).ceil() as i32;
        (0..=n)
            .flat_map(|i| [f64::from(i), -f64::from(i)])
            .map(|i| mitte + i * SCHRITT)
            .filter(|v| v.abs() <= rand + 1e-6)
            .find_map(|v| {
                let mut s = m.clone();
                (s.wand, s.rot) = (wand.to_string(), if wand == m.wand { m.rot } else { rot });
                (s.x, s.z) = ort::an_der_wand(def, self.spec, wand, v, v);
                let frei = !verdeckt(&self.loecher, &s)
                    && !e::in_wand(&self.sperren, &s)
                    && e::pruefen(&s, def, self.spec, alle, Some(&m.uid)).is_ok();
                frei.then_some(s)
            })
    }
}

/// Moves everything aside that covers a window; what finds no spot goes into `l`. Returns
/// how many pieces that were and the money for those the full storage does not take; none if
/// no window was covered.
pub fn freihaengen(stand: &mut WohnungStand, l: &mut Lager) -> Option<(usize, i64)> {
    let fenster = wohnung_raum::fenster(&stand.typ);
    let im_weg: Vec<Stueck> = stand
        .moebel
        .iter()
        .filter(|m| verdeckt(&fenster, m))
        .cloned()
        .collect();
    if im_weg.is_empty() {
        return None;
    }
    let raum = Raum::von(&stand.typ);
    let (mut raus, mut geld) = (0, 0);
    for m in im_weg {
        let def = kat::moebel_by_id(&m.teil)?;
        if let Some(p) = raum.haengen(&m, def, &stand.moebel) {
            let i = stand.moebel.iter().position(|o| o.uid == m.uid)?;
            stand.moebel[i] = p;
            continue;
        }
        stand.moebel.retain(|o| o.uid != m.uid);
        raus += 1;
        if !lager::legen(l, &m.teil, &m.farbe, 1) {
            geld += def.preis;
        }
    }
    // Taking back a deal would refer to the old spots.
    stand.buchungen.clear();
    super::einrichtung_nutzung::aufraeumen(stand);
    super::einrichtung_licht::aufraeumen(stand);
    stand.rev += 1;
    Some((raus, geld))
}

#[cfg(test)]
#[path = "einrichtung_fenster_tests.rs"]
mod tests;
