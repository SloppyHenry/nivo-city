//! Fits a stored furnishing into another room: a home that moved to a house of another kind
//! (`umzug.rs`) or a bought apartment whose plan changed (new address or rebuilt house).
//!
//! Every piece keeps its place between the walls: what stood at a wall stands at the same
//! wall again. If that spot is taken, inside an inner wall or in front of a window, the
//! nearest free one is used,
//! else the piece goes into the owner's storage. Own walls that no longer fit are taken down
//! and paid back, as is a piece the full storage does not take. Nothing gets lost.

use serde_json::json;

use super::einrichtung::{self as e, Stueck, WohnungStand, Wohnungen};
use super::einrichtung_fenster as fenster;
use super::moebel_katalog::{self as kat, MoebelDef, RaumSpec};
use super::moebel_lager::{self as lager, Lager};
use super::{umbau, wohnung_raum};

/// Puts the home of `spieler` into room model `typ` ("" or the same: nothing to do); returns
/// the money back.
pub fn neues_modell(w: &mut Wohnungen, spieler: &str, typ: &str) -> i64 {
    match w.eintraege.get(spieler) {
        Some(s) if kat::raum(typ).typ == typ && s.typ != typ => {}
        _ => return 0,
    }
    einpassen(w, spieler, typ).1
}

/// A bought apartment opened with the size the game builds it: fits the furnishing under
/// `schluessel` into `typ` if it was stored for another plan. Returns how many pieces went
/// into storage and the money back; None if nothing changed.
pub fn beim_betreten(w: &mut Wohnungen, schluessel: &str, typ: &str) -> Option<(usize, i64)> {
    let stand = w.eintraege.get(schluessel)?;
    if !wohnung_raum::mit_groesse(typ) || !wohnung_raum::ist_wohnung(&stand.typ) {
        return None;
    }
    if stand.typ != typ {
        return Some(einpassen(w, schluessel, typ));
    }
    mit_lager(w, schluessel, fenster::freihaengen)
}

fn einpassen(w: &mut Wohnungen, schluessel: &str, typ: &str) -> (usize, i64) {
    mit_lager(w, schluessel, |stand, l| stand_einpassen(stand, l, typ))
}

/// Changes the furnishing under `schluessel` together with its owner's storage.
fn mit_lager<T>(
    w: &mut Wohnungen,
    schluessel: &str,
    tun: impl FnOnce(&mut WohnungStand, &mut Lager) -> T,
) -> T {
    let spieler = wohnung_raum::spieler_von(schluessel).to_string();
    let mut l = w.lager.remove(&spieler).unwrap_or_default();
    let stand = w.eintraege.get_mut(schluessel).expect("stored home");
    let out = tun(stand, &mut l);
    if !l.is_empty() {
        w.lager.insert(spieler, l);
    }
    out
}

/// Fits `stand` into room model `typ`; what does not fit goes into `l`.
fn stand_einpassen(stand: &mut WohnungStand, l: &mut Lager, typ: &str) -> (usize, i64) {
    let (alt, neu) = (kat::raum(&stand.typ), kat::raum(typ));
    let raum = fenster::Raum::von(typ);
    let moebel = std::mem::take(&mut stand.moebel);
    stand.typ = typ.to_string();
    let mut raus = Vec::new();
    // Big pieces first: they have the fewest spots.
    let flaeche = |m: &&Stueck| kat::moebel_by_id(&m.teil).map_or(0.0, |d| d.breite * d.tiefe);
    let mut reihe: Vec<&Stueck> = moebel.iter().filter(|m| m.auf.is_empty()).collect();
    reihe.sort_by(|a, b| flaeche(b).total_cmp(&flaeche(a)));
    for m in reihe {
        let reiter: Vec<&Stueck> = moebel.iter().filter(|r| r.auf == m.uid).collect();
        let platz = kat::moebel_by_id(&m.teil).and_then(|d| platz(m, d, alt, &raum, &stand.moebel));
        let Some(p) = platz else {
            raus.push(m.clone());
            raus.extend(reiter.into_iter().cloned());
            continue;
        };
        for r in reiter {
            let mut r = r.clone();
            r.x = rund(r.x + p.x - m.x);
            r.z = rund(r.z + p.z - m.z);
            stand.moebel.push(r);
        }
        stand.moebel.push(p);
    }
    // Pieces whose carrier is missing in the save.
    let lose = |m: &&Stueck| !m.auf.is_empty() && !moebel.iter().any(|t| t.uid == m.auf);
    raus.extend(moebel.iter().filter(lose).cloned());
    let mut geld = waende(stand, alt, neu);
    for m in &raus {
        if !lager::legen(l, &m.teil, &m.farbe, 1) {
            geld += kat::moebel_by_id(&m.teil).map_or(0, |d| d.preis);
        }
    }
    stand
        .moebel
        .sort_by_key(|m| moebel.iter().position(|a| a.uid == m.uid));
    // Taking back a deal at full price would refer to the old room.
    stand.buchungen.clear();
    stand.belegt.clear();
    super::einrichtung_nutzung::aufraeumen(stand);
    super::einrichtung_licht::aufraeumen(stand);
    stand.rev += 1;
    (raus.len(), geld)
}

fn rund(v: f64) -> f64 {
    (v * 100.0).round() / 100.0
}

/// `v` between the walls of the old room, at the same share between those of the new one.
fn anteilig(v: f64, halb: f64, alt: f64, neu: f64) -> f64 {
    let (a, n) = (alt * 0.5 - halb, neu * 0.5 - halb);
    if a > 0.01 && n > 0.01 {
        rund((v / a).clamp(-1.0, 1.0) * n)
    } else {
        0.0
    }
}

/// The free spot for `m` nearest to its old one.
fn platz(
    m: &Stueck,
    def: &MoebelDef,
    alt: RaumSpec,
    raum: &fenster::Raum,
    alle: &[Stueck],
) -> Option<Stueck> {
    let neu = raum.spec;
    let (hx, hz) = e::half_size(def, m.rot);
    let mut p = m.clone();
    p.x = anteilig(m.x, hx, alt.breite, neu.breite);
    p.z = anteilig(m.z, hz, alt.tiefe, neu.tiefe);
    super::einrichtung_decke::hoehe(&mut p, def, neu);
    if def.montage == "wand" {
        return raum.haengen(&p, def, alle);
    }
    let passt =
        |s: &Stueck| !e::in_wand(&raum.sperren, s) && e::pruefen(s, def, neu, alle, None).is_ok();
    umbau::ringe().find_map(|(dx, dz)| {
        let mut s = p.clone();
        s.x = rund(p.x + dx);
        s.z = rund(p.z + dz);
        passt(&s).then_some(s)
    })
}

/// Builds the own walls again at the same share of the new room; returns the price of those
/// that do not fit and of the gaps cut into the old plan.
fn waende(stand: &mut WohnungStand, alt: RaumSpec, neu: RaumSpec) -> i64 {
    let mut geld = std::mem::take(&mut stand.abriss).len() as i64 * e::ABRISS_PREIS;
    for w in std::mem::take(&mut stand.waende) {
        let x = |v: f64| anteilig(v, 0.0, alt.breite, neu.breite);
        let z = |v: f64| anteilig(v, 0.0, alt.tiefe, neu.tiefe);
        let a = json!({
            "x0": x(w.x0), "z0": z(w.z0), "x1": x(w.x1), "z1": z(w.z1),
            "wand_art": w.art, "tuer": w.tuer,
        });
        if e::act_wand_bauen(stand, neu, &a, i64::MAX).is_err() {
            geld += e::wand_preis(&w);
        }
    }
    geld
}

#[cfg(test)]
#[path = "einpassen_tests.rs"]
mod tests;
