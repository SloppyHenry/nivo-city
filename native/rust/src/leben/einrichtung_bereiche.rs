//! The areas of a home that take a surface of their own: the floor and ceiling of every room
//! and every single wall, on both sides. Rooms and walls come from the floor plan of a bought
//! apartment; an authored home is one room. Coordinates are room coordinates (origin in the
//! middle of the floor).
//!
//! Keys: `boden:r3`, `decke:r3`, `wand:r3:-x` (wall of room 3 towards −x; a second one further
//! in is `-x2`) and `wand:w12:a` / `wand:w12:b` for the two sides of an own wall.

use serde::Serialize;

use super::einrichtung::{WandSegment, WohnungStand};
use super::moebel_katalog as kat;
use super::wohnung_raum;
use crate::interior::grundriss::{Grundriss, T};
use crate::interior::layout::{GLASS, PARTITION, WALL};

/// Half the thickness of an own wall (`home_furnishing.gd`).
const EIGENE_HALB: f64 = 0.08;
/// Half the thickness of a wall between rooms.
const WAND_HALB: f64 = 0.05;
/// Shorter pieces are wall ends, no walls.
const MIN_LAENGE: f64 = 0.3;
const NAH: f64 = 0.02;
const RICHTUNGEN: [(&str, [f64; 2]); 4] = [
    ("-x", [1.0, 0.0]),
    ("+x", [-1.0, 0.0]),
    ("-z", [0.0, 1.0]),
    ("+z", [0.0, -1.0]),
];

type Spanne = [f64; 2];

#[derive(Clone, Debug, Serialize)]
pub struct Raum {
    pub nr: usize,
    pub name: String,
    pub ebene: usize,
    /// `[x0, z0, x1, z1]`, together the floor of the room.
    pub rects: Vec<[f64; 4]>,
}

#[derive(Clone, Debug, Serialize)]
pub struct Wand {
    pub key: String,
    /// Room the side belongs to.
    pub raum: Option<usize>,
    pub ebene: usize,
    /// Direction the side faces (into its room).
    pub n: [f64; 2],
    /// `[x0, z0, x1, z1]` along the wall.
    pub strecken: Vec<[f64; 4]>,
}

#[derive(Clone, Debug, Default, Serialize)]
pub struct Bereiche {
    pub raeume: Vec<Raum>,
    pub waende: Vec<Wand>,
    /// Height from storey to storey (0 = only one).
    pub etage: f64,
}

impl Raum {
    pub fn flaeche(&self) -> f64 {
        let f = |r: &[f64; 4]| (r[2] - r[0]) * (r[3] - r[1]);
        self.rects.iter().map(f).sum()
    }

    fn hat(&self, x: f64, z: f64) -> bool {
        let drin = |r: &[f64; 4]| x >= r[0] && x <= r[2] && z >= r[1] && z <= r[3];
        self.rects.iter().any(drin)
    }
}

impl Wand {
    pub fn laenge(&self) -> f64 {
        let l = |s: &[f64; 4]| (s[2] - s[0]).abs() + (s[3] - s[1]).abs();
        self.strecken.iter().map(l).sum()
    }

    /// Side of an own wall (not part of the building).
    pub fn eigen(&self) -> bool {
        self.key.starts_with("wand:w")
    }
}

/// The areas of the home `stand`.
pub fn bereiche(stand: &WohnungStand) -> Bereiche {
    let mut out = match wohnung_raum::plan(&stand.typ) {
        Some(g) => aus_plan(&g),
        None => ein_raum(&stand.typ),
    };
    for w in &stand.waende {
        eigene_wand(&mut out, w);
    }
    out
}

fn ein_raum(typ: &str) -> Bereiche {
    let spec = kat::raum(typ);
    let (x, z) = (spec.breite * 0.5, spec.tiefe * 0.5);
    let rects = vec![[-x, -z, x, z]];
    let waende = RICHTUNGEN
        .iter()
        .enumerate()
        .map(|(i, (name, n))| {
            let (achse, c, von, bis) = kanten(&rects[0])[i];
            Wand {
                key: format!("wand:r0:{name}"),
                raum: Some(0),
                ebene: 0,
                n: *n,
                strecken: vec![strecke(achse, c, [von, bis])],
            }
        })
        .collect();
    Bereiche {
        raeume: vec![Raum {
            nr: 0,
            name: "Wohnung".to_string(),
            ebene: 0,
            rects,
        }],
        waende,
        etage: 0.0,
    }
}

/// The four edges of `r` in the order of [`RICHTUNGEN`]: (axis of the normal, its
/// coordinate, from, to).
fn kanten(r: &[f64; 4]) -> [(usize, f64, f64, f64); 4] {
    [
        (0, r[0], r[1], r[3]),
        (0, r[2], r[1], r[3]),
        (1, r[1], r[0], r[2]),
        (1, r[3], r[0], r[2]),
    ]
}

fn strecke(achse: usize, c: f64, s: Spanne) -> [f64; 4] {
    if achse == 0 {
        [c, s[0], c, s[1]]
    } else {
        [s[0], c, s[1], c]
    }
}

fn aus_plan(g: &Grundriss) -> Bereiche {
    let mut raeume: Vec<Raum> = g
        .raeume
        .iter()
        .enumerate()
        .map(|(nr, r)| Raum {
            nr,
            name: r.name.to_string(),
            ebene: r.ebene,
            rects: vec![r.rect],
        })
        .collect();
    for ebene in 0..g.etagen.max(1) {
        reste(g, ebene, &mut raeume);
    }
    let mut waende = Vec::new();
    for r in &raeume {
        waende.extend(raumwaende(g, r));
    }
    ecken(&mut waende);
    let (mx, mz) = (g.breite * 0.5, g.tiefe * 0.5);
    let mitte = |r: &mut [f64; 4]| {
        r[0] -= mx;
        r[2] -= mx;
        r[1] -= mz;
        r[3] -= mz;
    };
    raeume
        .iter_mut()
        .flat_map(|r| r.rects.iter_mut())
        .for_each(mitte);
    waende
        .iter_mut()
        .flat_map(|w| w.strecken.iter_mut())
        .for_each(mitte);
    Bereiche {
        raeume,
        waende,
        etage: if g.etagen > 1 { g.hoehe } else { 0.0 },
    }
}

/// Parts of the line `c` on `achse` between `s` with a full-height wall of storey `ebene`.
fn mauer(g: &Grundriss, ebene: usize, achse: usize, c: f64, s: Spanne) -> Vec<Spanne> {
    let (i, k) = if achse == 0 { (0, 2) } else { (2, 0) };
    let y0 = ebene as f64 * g.hoehe;
    let teile = g
        .blocks
        .iter()
        .filter(|b| matches!(b.role, WALL | PARTITION | GLASS))
        .filter(|b| b.min[1] > y0 && b.min[1] < y0 + g.hoehe && b.max[1] > y0 + 1.5)
        .filter(|b| b.min[i] < c + 0.12 && b.max[i] > c - 0.12)
        .map(|b| [b.min[k].max(s[0]), b.max[k].min(s[1])])
        .collect();
    vereint(teile)
}

fn vereint(mut teile: Vec<Spanne>) -> Vec<Spanne> {
    teile.retain(|t| t[1] - t[0] > 1e-6);
    teile.sort_by(|a, b| a[0].total_cmp(&b[0]));
    let mut out: Vec<Spanne> = Vec::new();
    for t in teile {
        match out.last_mut() {
            Some(l) if t[0] <= l[1] + NAH => l[1] = l[1].max(t[1]),
            _ => out.push(t),
        }
    }
    out
}

/// `s` without `weg`.
fn ohne(s: Spanne, weg: &[Spanne]) -> Vec<Spanne> {
    let mut out = Vec::new();
    let mut at = s[0];
    for w in vereint(weg.to_vec()) {
        if w[0] > at + 1e-6 {
            out.push([at, w[0].min(s[1])]);
        }
        at = at.max(w[1]);
    }
    if at < s[1] - 1e-6 {
        out.push([at, s[1]]);
    }
    out
}

fn summe(teile: &[Spanne]) -> f64 {
    teile.iter().map(|t| t[1] - t[0]).sum()
}

/// Common edges of two rectangles side by side: (axis, coordinate, span).
fn beruehrung(a: &[f64; 4], b: &[f64; 4]) -> Option<(usize, f64, Spanne)> {
    let (ka, kb) = (kanten(a), kanten(b));
    for (i, j) in [(0, 1), (1, 0), (2, 3), (3, 2)] {
        let s = [ka[i].2.max(kb[j].2), ka[i].3.min(kb[j].3)];
        if (ka[i].1 - kb[j].1).abs() < NAH && s[1] - s[0] > NAH {
            return Some((ka[i].0, ka[i].1, s));
        }
    }
    None
}

/// Gives the floor no room of the plan covers (entrance zone, stairwell) to the neighbour it
/// is most open to.
fn reste(g: &Grundriss, ebene: usize, raeume: &mut [Raum]) {
    let innen = [T, T, g.breite - T, g.tiefe - T];
    let linien = |i: usize| {
        let mut v = vec![innen[i], innen[i + 2]];
        for r in raeume.iter().filter(|r| r.ebene == ebene) {
            v.extend(r.rects.iter().flat_map(|q| [q[i], q[i + 2]]));
        }
        v.sort_by(f64::total_cmp);
        v.dedup_by(|a, b| (*a - *b).abs() < NAH);
        v
    };
    let (xs, zs) = (linien(0), linien(1));
    let mut offen = Vec::new();
    for x in xs.windows(2) {
        for z in zs.windows(2) {
            let (cx, cz) = ((x[0] + x[1]) * 0.5, (z[0] + z[1]) * 0.5);
            if !raeume.iter().any(|r| r.ebene == ebene && r.hat(cx, cz)) {
                offen.push([x[0], z[0], x[1], z[1]]);
            }
        }
    }
    while !offen.is_empty() {
        let mut beste = (0.0, 0, 0);
        for (i, zelle) in offen.iter().enumerate() {
            for (j, r) in raeume.iter().enumerate().filter(|(_, r)| r.ebene == ebene) {
                let mut wert = 0.0;
                for (achse, c, s) in r.rects.iter().filter_map(|q| beruehrung(zelle, q)) {
                    let zu = summe(&mauer(g, ebene, achse, c, s));
                    // Behind a wall only if nothing is open.
                    wert += (s[1] - s[0] - zu).max(0.0) + 0.001 * (s[1] - s[0]);
                }
                if wert > beste.0 {
                    beste = (wert, i, j);
                }
            }
        }
        if beste.0 <= 0.0 {
            return;
        }
        let zelle = offen.swap_remove(beste.1);
        raeume[beste.2].rects.push(zelle);
    }
}

/// The walls around room `r`: one per side, and one more for every step in the outline.
fn raumwaende(g: &Grundriss, r: &Raum) -> Vec<Wand> {
    let mut out = Vec::new();
    for (i, (name, n)) in RICHTUNGEN.iter().enumerate() {
        let achse = i / 2;
        let mut ebenen: Vec<(f64, Vec<Spanne>)> = Vec::new();
        for (q, rect) in r.rects.iter().enumerate() {
            let (_, c, von, bis) = kanten(rect)[i];
            let innen: Vec<Spanne> = r
                .rects
                .iter()
                .enumerate()
                .filter(|(k, _)| *k != q)
                .filter_map(|(_, b)| beruehrung(rect, b))
                .filter(|t| t.0 == achse && (t.1 - c).abs() < NAH)
                .map(|t| t.2)
                .collect();
            let teile: Vec<Spanne> = ohne([von, bis], &innen)
                .into_iter()
                .flat_map(|s| mauer(g, r.ebene, achse, c, s))
                .collect();
            match ebenen.iter_mut().find(|e| (e.0 - c).abs() < NAH) {
                Some(e) => e.1.extend(teile),
                None => ebenen.push((c, teile)),
            }
        }
        ebenen.sort_by(|a, b| a.0.total_cmp(&b.0));
        let mut nr = 0;
        for (c, teile) in ebenen {
            let mut teile = vereint(teile);
            teile.retain(|t| t[1] - t[0] >= MIN_LAENGE);
            if teile.is_empty() {
                continue;
            }
            nr += 1;
            let zahl = if nr > 1 {
                nr.to_string()
            } else {
                String::new()
            };
            out.push(Wand {
                key: format!("wand:r{}:{name}{zahl}", r.nr),
                raum: Some(r.nr),
                ebene: r.ebene,
                n: *n,
                strecken: teile.iter().map(|t| strecke(achse, c, *t)).collect(),
            });
        }
    }
    out
}

/// Rooms end in the middle of their walls: where a wall turns a corner outwards its face is
/// half a wall longer, unless the wall goes on in the next room.
fn ecken(waende: &mut [Wand]) {
    let alle: Vec<(usize, [f64; 2], [f64; 4])> = waende
        .iter()
        .flat_map(|w| w.strecken.iter().map(|s| (w.ebene, w.n, *s)))
        .collect();
    for w in waende.iter_mut() {
        let k = usize::from(w.n[0] != 0.0);
        for s in &mut w.strecken {
            let weiter = |ende: f64| {
                alle.iter().any(|(e, n, t)| {
                    *e == w.ebene
                        && *n == w.n
                        && *t != *s
                        && (t[1 - k] - s[1 - k]).abs() < NAH
                        && ((t[k] - ende).abs() < NAH || (t[k + 2] - ende).abs() < NAH)
                })
            };
            let (a, b) = (weiter(s[k]), weiter(s[k + 2]));
            if !a {
                s[k] -= WAND_HALB;
            }
            if !b {
                s[k + 2] += WAND_HALB;
            }
        }
    }
}

fn eigene_wand(out: &mut Bereiche, w: &WandSegment) {
    let laengs = (w.x1 - w.x0).abs() >= (w.z1 - w.z0).abs();
    let (mx, mz) = ((w.x0 + w.x1) * 0.5, (w.z0 + w.z1) * 0.5);
    for (name, v) in [("a", -1.0), ("b", 1.0)] {
        let n = if laengs { [0.0, v] } else { [v, 0.0] };
        let (dx, dz) = (n[0] * EIGENE_HALB, n[1] * EIGENE_HALB);
        let (px, pz) = (mx + 2.0 * dx, mz + 2.0 * dz);
        let raum = out.raeume.iter().find(|r| r.ebene == 0 && r.hat(px, pz));
        let wand = Wand {
            key: format!("wand:{}:{name}", w.uid),
            raum: raum.map(|r| r.nr),
            ebene: 0,
            n,
            strecken: vec![[
                w.x0.min(w.x1) + dx,
                w.z0.min(w.z1) + dz,
                w.x0.max(w.x1) + dx,
                w.z0.max(w.z1) + dz,
            ]],
        };
        out.waende.push(wand);
    }
}

#[cfg(test)]
#[path = "einrichtung_bereiche_tests.rs"]
mod tests;
