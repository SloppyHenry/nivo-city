//! Cuts the triangles of a room's mesh along its areas (`einrichtung_bereiche.rs`), so every
//! area with a surface of its own gets a thin sheet of exactly its shape, with all windows and
//! doorways, just in front of the wall, floor or ceiling as built.

use std::collections::BTreeMap;

use super::einrichtung::WohnungStand;
use super::einrichtung_bereiche::{Bereiche, bereiche};
use super::einrichtung_flaechen as flaechen;

/// Distance of the sheet from what it covers.
const VOR: f64 = 0.004;
/// A wall's face lies this close to the line its room ends at.
const WAND_NAH: f64 = 0.07;

type Punkt = [f64; 3];

/// Triangles (three corners each) and the direction they face.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Blatt {
    pub ecken: Vec<Punkt>,
    pub normalen: Vec<Punkt>,
}

/// Sheets of kind `art` for the triangles `netz` in room coordinates with the floor at y = 0:
/// surface id -> sheet.
pub fn blaetter(stand: &WohnungStand, art: &str, netz: &Blatt) -> BTreeMap<String, Blatt> {
    let mut out: BTreeMap<String, Blatt> = BTreeMap::new();
    let ganze_decke = art == "decke" && stand.decke != flaechen::DECKE;
    let vorn = format!("{art}:");
    if !ganze_decke && !stand.flaechen.keys().any(|k| k.starts_with(&vorn)) {
        return out;
    }
    let b = bereiche(stand);
    for (dreieck, n) in netz
        .ecken
        .as_chunks::<3>()
        .0
        .iter()
        .zip(netz.normalen.as_chunks::<3>().0)
    {
        let n = n[0];
        for (key, schnitt) in fenster(&b, art, dreieck, n) {
            let id = flaechen::gilt(stand, &key);
            let eigen = stand.flaechen.contains_key(&key);
            if !(eigen || ganze_decke) || (art == "decke" && id == flaechen::DECKE) {
                continue;
            }
            let form = beschnitten(dreieck, schnitt);
            let blatt = out.entry(id.to_string()).or_default();
            for i in 1..form.len().saturating_sub(1) {
                for p in [form[0], form[i], form[i + 1]] {
                    blatt.ecken.push([0, 1, 2].map(|k| p[k] + n[k] * VOR));
                    blatt.normalen.push(n);
                }
            }
        }
    }
    out.retain(|_, s| !s.ecken.is_empty());
    out
}

/// The areas a triangle facing `n` can lie in, each with its bounds `[x0, z0, x1, z1]`.
fn fenster(b: &Bereiche, art: &str, d: &[Punkt], n: Punkt) -> Vec<(String, [f64; 4])> {
    let mitte = (d[0][1] + d[1][1] + d[2][1]) / 3.0;
    let ebene = if b.etage > 0.0 {
        ((mitte + 0.02) / b.etage).floor().max(0.0) as usize
    } else {
        0
    };
    if art == "wand" {
        return b
            .waende
            .iter()
            .filter(|w| !w.eigen() && w.ebene == ebene && w.n[0] * n[0] + w.n[1] * n[2] > 0.9)
            .flat_map(|w| w.strecken.iter().map(move |s| (w, *s)))
            .filter_map(|(w, s)| {
                let quer = w.n[0] != 0.0;
                let (at, c) = if quer {
                    (d[0][0], s[0])
                } else {
                    (d[0][2], s[1])
                };
                let mut r = s;
                let (von, bis) = if quer { (0, 2) } else { (1, 3) };
                r[von] = c - 1.0;
                r[bis] = c + 1.0;
                ((at - c).abs() <= WAND_NAH).then(|| (w.key.clone(), r))
            })
            .collect();
    }
    let richtig = if art == "boden" {
        n[1] > 0.9
    } else {
        n[1] < -0.9
    };
    if !richtig {
        return Vec::new();
    }
    b.raeume
        .iter()
        .filter(|r| r.ebene == ebene)
        .flat_map(|r| {
            r.rects
                .iter()
                .map(move |q| (format!("{art}:r{}", r.nr), *q))
        })
        .collect()
}

/// The part of `form` inside the floor rectangle `r`.
fn beschnitten(form: &[Punkt], r: [f64; 4]) -> Vec<Punkt> {
    let mut out = form.to_vec();
    for (achse, grenze, v) in [
        (0, r[0], 1.0),
        (0, r[2], -1.0),
        (2, r[1], 1.0),
        (2, r[3], -1.0),
    ] {
        let tiefe = |p: &Punkt| (p[achse] - grenze) * v;
        let alt = std::mem::take(&mut out);
        for (i, p) in alt.iter().enumerate() {
            let q = &alt[(i + 1) % alt.len()];
            let (a, b) = (tiefe(p), tiefe(q));
            if a >= 0.0 {
                out.push(*p);
            }
            if (a > 0.0 && b < 0.0) || (a < 0.0 && b > 0.0) {
                let t = a / (a - b);
                out.push([0, 1, 2].map(|k| p[k] + (q[k] - p[k]) * t));
            }
        }
    }
    if flaeche(&out) < 1e-5 {
        out.clear();
    }
    out
}

fn flaeche(form: &[Punkt]) -> f64 {
    let mut s = [0.0; 3];
    for i in 1..form.len().saturating_sub(1) {
        let u = [0, 1, 2].map(|k| form[i][k] - form[0][k]);
        let w = [0, 1, 2].map(|k| form[i + 1][k] - form[0][k]);
        s[0] += u[1] * w[2] - u[2] * w[1];
        s[1] += u[2] * w[0] - u[0] * w[2];
        s[2] += u[0] * w[1] - u[1] * w[0];
    }
    (s[0] * s[0] + s[1] * s[1] + s[2] * s[2]).sqrt() * 0.5
}

#[cfg(test)]
#[path = "einrichtung_zuschnitt_tests.rs"]
mod tests;
