//! Table of the facade windows of all houses with homes (`resources/interiors/fenster.json`),
//! so the plan of a home can take its windows from the facade without loading the model
//! (`interior/ausblick.rs` reads it). One line per model: a list of storeys, each {number of
//! the home: windows} or the number of an earlier storey that looks the same.

use std::collections::BTreeMap;

use serde_json::{Value, json};

use super::einheiten::{self, Art, Einheit};
use super::fenster::{Fenster, Status};
use super::haus::Haus;
use super::{V3, form, plus};
use crate::interior::ausblick::{Fassadenfenster, HINTEN, LINKS, RECHTS, VORN};

/// Distance of the samples along a window that may belong to several homes, and the least
/// width of the part a home gets.
const SCHRITT: f64 = 0.25;
const TEIL: f64 = 0.4;
/// Floor slab with ceiling: the storey height less the clear height.
const DECKE: f64 = 0.35;

fn rund(v: f64) -> f64 {
    (v * 1000.0).round() / 1000.0 + 0.0
}

/// The table line of a house: every window of its facade that is not closed on purpose.
pub fn zeile(haus: &Haus, art: &Art, liste: &[Fenster]) -> Value {
    let etagen: Vec<BTreeMap<String, Value>> = (0..haus.boeden.len())
        .map(|i| {
            let homes = einheiten::einheiten(haus, art, i, umriss(liste, i));
            let mut je: BTreeMap<i64, Vec<Fassadenfenster>> =
                homes.iter().map(|e| (e.nr, Vec::new())).collect();
            let hier = liste.iter().filter(|w| w.etage == i);
            for w in hier.filter(|w| !matches!(w.status, Status::NurInnen | Status::Blind)) {
                for (e, strecke) in teile(haus, art, &homes, w) {
                    je.entry(e.nr)
                        .or_default()
                        .push(eintrag(haus, e, w, strecke));
                }
            }
            je.into_iter()
                .map(|(nr, mut f)| {
                    f.sort_by(|a, b| {
                        let folge = |f: &Fassadenfenster| [f.wand as f64, f.anteil[0], f.unten];
                        folge(a).partial_cmp(&folge(b)).expect("numbers")
                    });
                    (
                        nr.to_string(),
                        f.iter().map(Fassadenfenster::json).collect(),
                    )
                })
                .collect()
        })
        .collect();
    let zeilen =
        etagen
            .iter()
            .enumerate()
            .map(|(i, e)| match etagen[..i].iter().position(|f| f == e) {
                Some(gleich) => json!(gleich),
                None => json!(e),
            });
    zeilen.collect()
}

/// Outline of storey `etage` by its windows; none unless they look in all four directions.
fn umriss(liste: &[Fenster], etage: usize) -> Option<[f64; 4]> {
    let mut r = [
        f64::INFINITY,
        f64::INFINITY,
        f64::NEG_INFINITY,
        f64::NEG_INFINITY,
    ];
    for w in liste.iter().filter(|w| w.etage == etage) {
        for (k, n) in [w.n[0], w.n[2]].into_iter().enumerate() {
            if n < -0.99 {
                r[k] = r[k].min(-w.ab);
            } else if n > 0.99 {
                r[k + 2] = r[k + 2].max(w.ab);
            }
        }
    }
    r.iter().all(|v| v.is_finite()).then_some(r)
}

/// The homes behind a window with the stretch each one has (along `quer(n)`): a window band
/// may run past several of them.
fn teile<'a>(
    haus: &Haus,
    art: &Art,
    homes: &'a [Einheit],
    w: &Fenster,
) -> Vec<(&'a Einheit, [f64; 2])> {
    let (lo, hi) = (w.lo[0], w.hi[0]);
    let n = ((hi - lo) / SCHRITT).ceil().max(1.0) as usize;
    let breit = (hi - lo) / n as f64;
    let mitte = (w.lo[1] + w.hi[1]) * 0.5;
    let mut out: Vec<(&Einheit, [f64; 2])> = Vec::new();
    for i in 0..n {
        let a = lo + breit * i as f64;
        let p = plus(w.punkt(a + breit * 0.5, mitte), w.n, -0.6);
        let Some(e) = einheiten::dahinter(haus, art, homes, p) else {
            continue;
        };
        match out.last_mut() {
            Some((f, s)) if f.nr == e.nr && a - s[1] < breit * 0.5 => s[1] = a + breit,
            _ => out.push((e, [a, a + breit])),
        }
    }
    out.retain(|(_, s)| s[1] - s[0] >= TEIL.min(hi - lo) - 1e-6);
    out
}

/// The part `strecke` of window `w` as home `e` sees it.
fn eintrag(haus: &Haus, e: &Einheit, w: &Fenster, strecke: [f64; 2]) -> Fassadenfenster {
    let flach = |v: V3| [v[0], v[2]];
    let mal = |a: [f64; 2], b: [f64; 2]| a[0] * b[0] + a[1] * b[1];
    let (n, [quer_a, tief_a]) = (flach(w.n), e.achsen());
    let (nx, nz) = (mal(n, quer_a), mal(n, tief_a));
    let (wand, achse) = if nz.abs() >= nx.abs() - 1e-6 {
        (if nz > 0.0 { HINTEN } else { VORN }, quer_a)
    } else {
        (if nx > 0.0 { RECHTS } else { LINKS }, tief_a)
    };
    let [a, c] = e.strecke(achse);
    let lage = strecke.map(|x| {
        let p = mal(flach(w.punkt(x, 0.0)), achse);
        ((p - a) / (c - a).max(0.1)).clamp(0.0, 1.0)
    });
    let bild = form::von_aussen(haus, w);
    let ganz = (strecke[1] - strecke[0]) / (w.hi[0] - w.lo[0]);
    let felder = (bild.sprossen[0] + 1) as f64 * ganz;
    let hoch = lichte(haus, w.etage);
    Fassadenfenster {
        wand,
        anteil: [lage[0].min(lage[1]), lage[0].max(lage[1])].map(rund),
        unten: rund((w.lo[1] - haus.boeden[w.etage]) / hoch),
        breite: rund((strecke[1] - strecke[0]) / hoch),
        hoehe: rund((w.hi[1] - w.lo[1]) / hoch),
        sprossen: [felder.round().max(1.0) as usize - 1, bild.sprossen[1]],
        tuer: form::bodentief(haus, w) && form::am_balkon(haus, w),
        bogen: bild.bogen(),
        rahmen: form::rahmen(haus, w),
    }
}

/// Clear height of a storey; the topmost one counts like the one below.
fn lichte(haus: &Haus, etage: usize) -> f64 {
    let b = &haus.boeden;
    let i = etage.min(b.len().saturating_sub(2));
    let hoch = if b.len() < 2 { 3.0 } else { b[i + 1] - b[i] };
    (hoch - DECKE).max(1.5)
}
