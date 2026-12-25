//! A bought apartment that no longer exists while no other one is free (`umzug.rs`): the owner
//! gets the full price and the open rent back, the furniture goes into the storage, and what was
//! spent on walls and surfaces is paid. The entry is gone afterwards, so this happens once.

use super::eigentum::{KUENDIGUNG, VERMIETET};
use super::einrichtung::{self as e, WohnungStand, Wohnungen};
use super::moebel_katalog as kat;
use super::moebel_lager::{self as lager, Lager};
use super::{Leben, einrichtung_flaechen, wohnung_raum};
use crate::interior::wohnung;

/// What the owner got back.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Abloesung {
    pub geld: i64,
    /// Pieces that went into the storage.
    pub moebel: usize,
}

/// Takes apartment `adresse` of `spieler` out of `leben` and pays for it; None if it is not theirs.
pub fn abloesen(
    leben: &mut Leben,
    w: &mut Wohnungen,
    spieler: &str,
    adresse: &str,
    jetzt: i64,
) -> Option<Abloesung> {
    let i = leben.eigentum.iter().position(|e| e.adresse == adresse)?;
    let e = leben.eigentum.remove(i);
    let wert = if e.wert.is_empty() { adresse } else { &e.wert };
    let katalog = wohnung::adresse(wert).map_or(0, |a| wohnung::preis(&a));
    let mut out = Abloesung {
        geld: e.preis.max(katalog),
        moebel: 0,
    };
    if e.stand == VERMIETET || e.stand == KUENDIGUNG {
        let ende = if e.stand == KUENDIGUNG {
            jetzt.min(e.bis)
        } else {
            jetzt
        };
        out.geld += (ende - e.abgerechnet).max(0) / 3600 * e.miete;
    }
    let schluessel = wohnung_raum::schluessel(spieler, adresse);
    if let Some(stand) = w.eintraege.remove(&schluessel) {
        let l = w.lager.entry(spieler.to_string()).or_default();
        let (moebel, geld) = ausraeumen(&stand, l);
        out.moebel = moebel;
        out.geld += geld;
        w.lager.retain(|_, l| !l.is_empty());
    }
    Some(out)
}

/// Empties `stand` into the storage `l`: how many pieces went there, and the money for own
/// walls, gaps, surfaces and what the full storage does not take.
fn ausraeumen(stand: &WohnungStand, l: &mut Lager) -> (usize, i64) {
    let mut geld = stand.waende.iter().map(e::wand_preis).sum::<i64>();
    geld += stand.abriss.len() as i64 * e::ABRISS_PREIS;
    geld += einrichtung_flaechen::bezahlt(stand);
    let mut moebel = 0;
    for m in &stand.moebel {
        if lager::legen(l, &m.teil, &m.farbe, 1) {
            moebel += 1;
        } else {
            geld += kat::moebel_by_id(&m.teil).map_or(0, |d| d.preis);
        }
    }
    (moebel, geld)
}

#[cfg(test)]
#[path = "abloesung_tests.rs"]
mod tests;
