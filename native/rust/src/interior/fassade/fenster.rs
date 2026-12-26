//! Finds the windows of a facade and looks behind them. Every pane is sampled each 12.5 cm:
//! from outside it must be visible, behind it there must be a room, and a pane seen from a
//! room must lead into the open.

use std::collections::{BTreeMap, BTreeSet};

use super::haus::{AUSSEN, Ebene, Haus, ZELLE, quer};
use super::{OBEN, V3, dot, mal, plus};

/// Free depth behind the pane that counts as a view into a room: wall (0.25 m) plus half a metre.
const FREI: f64 = 0.75;
/// Something solid this close outside a pane closes it (0.25 m wall plus cornice).
const ZU: f64 = 0.4;
/// Share of open cells: the cross bars take at most a quarter of a window, a slab or a wall more.
const GUT: f64 = 0.7;
const SCHLECHT: f64 = 0.3;
/// Cells further apart than the bars of a cross (two voxels of 0.125 m) are two windows.
const LUECKE: i32 = 2;
const MIN_FLAECHE: f64 = 0.15;
/// Narrower panes are jambs and mitres (one voxel of 0.25 m), not windows.
const MIN_SEITE: f64 = 0.4;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Status {
    Ok,
    /// Partly built up from inside.
    Teils,
    /// A wall right behind the pane.
    Zu,
    /// Space behind it, but no room in the metadata.
    OhneRaum,
    /// Only seen from a room; outside there is a wall.
    NurInnen,
    /// Closed on purpose (extra `blind_json`).
    Blind,
}

#[derive(Clone, Debug)]
pub struct Fenster {
    pub etage: usize,
    /// Direction the visible side faces.
    pub n: V3,
    /// Place of the pane along `n`.
    pub ab: f64,
    /// Lower left and upper right corner: along `quer(n)` and height.
    pub lo: [f64; 2],
    pub hi: [f64; 2],
    pub status: Status,
    /// What covers most of it (`haus::AUSSEN`, `INNEN`, `MOEBEL`).
    pub grund: u8,
    zahl: usize,
    offen: usize,
    nur_innen: bool,
    gruende: [usize; 3],
    raeume: BTreeMap<String, usize>,
}

/// One pane cell with what lies behind it.
struct Zelle {
    frei: f64,
    teil: u8,
    raum: String,
}

pub fn alle(haus: &Haus) -> Vec<Fenster> {
    let mut out = Vec::new();
    for e in &haus.ebenen {
        ebene(haus, e, &mut out);
    }
    let mut out = verbinden(out);
    rueckseiten(&mut out);
    out.retain(|w| (0..2).all(|k| w.hi[k] - w.lo[k] >= MIN_SEITE));
    blinde(haus, &mut out);
    out
}

/// The room side of a window may have a pane of its own: it is the back of a window found from
/// outside and not one more. Through an open door it can even be seen from outside.
fn rueckseiten(liste: &mut Vec<Fenster>) {
    let aussen: Vec<Fenster> = liste.iter().filter(|w| !w.nur_innen).cloned().collect();
    liste.retain(|w| {
        let durch_die_tuer = || {
            let g = w.gewendet();
            w.status != Status::Ok
                && aussen
                    .iter()
                    .any(|o| o.status == Status::Ok && g.rueckseite_von(o))
        };
        if w.nur_innen {
            !aussen.iter().any(|o| w.rueckseite_von(o))
        } else {
            !durch_die_tuer()
        }
    });
}

impl Fenster {
    /// Point on the pane, `x` along `quer(n)`, at height `y`.
    pub fn punkt(&self, x: f64, y: f64) -> V3 {
        plus(plus(mal(self.n, self.ab), quer(self.n), x), OBEN, y)
    }

    fn urteil(&mut self) {
        let anteil = self.offen as f64 / self.zahl as f64;
        self.grund = (0..3u8)
            .rev()
            .max_by_key(|&i| self.gruende[i as usize])
            .unwrap_or(AUSSEN);
        let raum = self
            .raeume
            .iter()
            .max_by_key(|r| r.1)
            .is_some_and(|r| !r.0.is_empty());
        self.status = match anteil {
            _ if self.nur_innen => Status::NurInnen,
            a if a < SCHLECHT => Status::Zu,
            a if a < GUT => Status::Teils,
            _ if raum => Status::Ok,
            _ => Status::OhneRaum,
        };
    }

    /// The same pane, looked at from the other side.
    fn gewendet(&self) -> Fenster {
        Fenster {
            n: mal(self.n, -1.0),
            ab: -self.ab,
            lo: [-self.hi[0], self.lo[1]],
            hi: [-self.lo[0], self.hi[1]],
            ..self.clone()
        }
    }

    /// Same wall, close together, and much of this pane lies (the frame hides the rim) on the other one.
    fn rueckseite_von(&self, o: &Fenster) -> bool {
        let deckt = |k: usize| {
            let halb = (self.hi[k] - self.lo[k]) * 0.4;
            self.hi[k].min(o.hi[k]) - self.lo[k].max(o.lo[k]) > halb
        };
        dot(self.n, o.n) > 0.99 && (self.ab - o.ab).abs() <= ZU && deckt(0) && deckt(1)
    }

    fn beruehrt(&self, o: &Fenster) -> bool {
        self.etage == o.etage
            && self.nur_innen == o.nur_innen
            && dot(self.n, o.n) > 0.99
            && (self.ab - o.ab).abs() < 0.3
            && (0..2).all(|k| self.lo[k] - 0.26 < o.hi[k] && o.lo[k] - 0.26 < self.hi[k])
    }

    fn aufnehmen(&mut self, o: Fenster) {
        for k in 0..2 {
            self.lo[k] = self.lo[k].min(o.lo[k]);
            self.hi[k] = self.hi[k].max(o.hi[k]);
        }
        self.zahl += o.zahl;
        self.offen += o.offen;
        for (a, b) in self.gruende.iter_mut().zip(o.gruende) {
            *a += b;
        }
        for (r, n) in o.raeume {
            *self.raeume.entry(r).or_default() += n;
        }
        self.urteil();
    }
}

fn ebene(haus: &Haus, e: &Ebene, out: &mut Vec<Fenster>) {
    let n = e.n;
    let u = quer(n);
    let mut aussen = BTreeMap::new();
    let mut innen = BTreeMap::new();
    let typ = |p: V3| haus.raum(p, 0.15).map(|r| r.typ.clone());
    for &c in &e.zellen {
        let (x, y) = lage(c);
        let p = plus(plus(mal(n, e.ab), u, x), OBEN, y);
        if haus.im_freien(plus(p, n, 0.02), n) {
            let (frei, teil) = haus.wand(plus(p, n, -0.02), mal(n, -1.0), FREI);
            let innen = plus(p, n, -0.6);
            let hoch = || haus.hoher_raum(innen).map(|r| r.typ.clone());
            let raum = typ(innen).or_else(hoch).unwrap_or_default();
            aussen.insert(c, Zelle { frei, teil, raum });
        } else if let Some(raum) = typ(plus(p, n, 0.5))
            && typ(plus(p, n, -0.8)).is_none()
            && haus.wand(plus(p, n, -0.02), mal(n, -1.0), ZU).0 < ZU
        {
            let (frei, teil) = (0.0, AUSSEN);
            innen.insert(c, Zelle { frei, teil, raum });
        }
    }
    for g in gruppen(haus, &aussen) {
        out.extend(fenster(haus, &g, &aussen, (n, e.ab, false)));
    }
    for g in gruppen(haus, &innen) {
        out.extend(fenster(haus, &g, &innen, (n, e.ab, true)));
    }
}

/// Middle of a cell along the wall and in height.
fn lage(c: (i32, i32)) -> (f64, f64) {
    (
        (f64::from(c.0) + 0.5) * ZELLE,
        (f64::from(c.1) + 0.5) * ZELLE,
    )
}

/// Connected cells per storey.
fn gruppen(haus: &Haus, zellen: &BTreeMap<(i32, i32), Zelle>) -> Vec<Vec<(i32, i32)>> {
    let mut out = Vec::new();
    let mut offen: BTreeSet<(i32, i32)> = zellen.keys().copied().collect();
    let etage = |c: (i32, i32)| haus.etage(lage(c).1);
    while let Some(start) = offen.pop_first() {
        let mut gruppe = vec![start];
        let mut i = 0;
        while i < gruppe.len() {
            let c = gruppe[i];
            i += 1;
            for s in -LUECKE - 1..=LUECKE + 1 {
                for nah in [(c.0 + s, c.1), (c.0, c.1 + s)] {
                    if offen.contains(&nah) && etage(nah) == etage(start) {
                        offen.remove(&nah);
                        gruppe.push(nah);
                    }
                }
            }
        }
        out.push(gruppe);
    }
    out
}

fn fenster(
    haus: &Haus,
    gruppe: &[(i32, i32)],
    zellen: &BTreeMap<(i32, i32), Zelle>,
    (n, ab, nur_innen): (V3, f64, bool),
) -> Option<Fenster> {
    if (gruppe.len() as f64) * ZELLE * ZELLE < MIN_FLAECHE {
        return None;
    }
    let mut lo = [f64::INFINITY; 2];
    let mut hi = [f64::NEG_INFINITY; 2];
    let mut offen = 0;
    let mut gruende = [0; 3];
    let mut raeume = BTreeMap::new();
    for c in gruppe {
        let (x, y) = lage(*c);
        for (k, v) in [x, y].into_iter().enumerate() {
            lo[k] = lo[k].min(v - ZELLE * 0.5);
            hi[k] = hi[k].max(v + ZELLE * 0.5);
        }
        let z = &zellen[c];
        if z.frei >= FREI {
            offen += 1;
            *raeume.entry(z.raum.clone()).or_default() += 1;
        } else {
            gruende[z.teil as usize] += 1;
        }
    }
    let etage = haus.etage((lo[1] + hi[1]) * 0.5);
    // From inside the pane faces the other way.
    let (n, ab, lo, hi) = if nur_innen {
        (mal(n, -1.0), -ab, [-hi[0], lo[1]], [-lo[0], hi[1]])
    } else {
        (n, ab, lo, hi)
    };
    let mut out = Fenster {
        etage,
        n,
        ab,
        lo,
        hi,
        status: Status::Ok,
        grund: AUSSEN,
        zahl: gruppe.len(),
        offen,
        nur_innen,
        gruende,
        raeume,
    };
    out.urteil();
    Some(out)
}

/// One opening may hold panes in two depths (sash windows): join them.
fn verbinden(liste: Vec<Fenster>) -> Vec<Fenster> {
    let mut out: Vec<Fenster> = Vec::new();
    for w in liste {
        match out.iter_mut().find(|o| o.beruehrt(&w)) {
            Some(o) => o.aufnehmen(w),
            None => out.push(w),
        }
    }
    out
}

/// Panes closed on purpose: the house lists them in the extra `blind_json` ([x, y, z] in
/// Blender axes, one point per pane cell).
fn blinde(haus: &Haus, liste: &mut [Fenster]) {
    for q in haus.liste("blind_json") {
        let zahl = |i: usize| q[i].as_f64().unwrap_or(f64::NAN);
        let p = [zahl(0), zahl(2), -zahl(1)];
        for w in liste.iter_mut().filter(|w| w.status != Status::Ok) {
            let at = [dot(p, quer(w.n)), p[1]];
            let drin = (0..2).all(|k| (w.lo[k] - 0.13..w.hi[k] + 0.13).contains(&at[k]));
            if drin && (dot(p, w.n) - w.ab).abs() < 0.4 {
                w.status = Status::Blind;
            }
        }
    }
}
