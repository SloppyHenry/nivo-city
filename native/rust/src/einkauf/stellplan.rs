//! Puts furniture into a sales room (`moeblierung.rs`): what stands where, which floor stays
//! free, rows along the walls and down the middle.

use super::Raum;
use super::auslage::gedreht;
use super::plan::{Fach, Moebel, Plan};
use super::regale::{Bau, GANG, REGAL_T, faecher, moebel};
use super::wege::{Rechteck, Wege};
use crate::leben::geschaeft::Ware;
use crate::leben::moebel_angebot;

/// Half the width of the way in, and how deep it stays free.
pub const EINGANG: f64 = 0.95;
pub const EINGANG_TIEF: f64 = 1.5;
/// The way to the hallway in the middle of the back wall of narrow houses.
const FLUR: f64 = 0.65;
const FLUR_TIEF: f64 = 0.9;
/// Wider sales rooms are halls without such a door.
const HALLE_B: f64 = 11.0;
const LUFT: f64 = 0.03;
/// The floor in front of an inner door (half as wide, m).
pub(super) const TUER_HALB: f64 = 0.6;
const TUER_TIEF: f64 = 1.0;

/// The room counts as full after so many pieces that found no place.
const VERGEBLICH: usize = 12;

pub struct Laden {
    pub raum: Raum,
    /// Nothing may stand here, but it may be shared as walking space.
    pub(super) wege: Vec<Rechteck>,
    pub(super) koerper: Vec<Rechteck>,
    /// Outline and height of what hides the wall behind it.
    pub(super) hoch: Vec<(Rechteck, f64)>,
    pub plan: Plan,
}

pub(super) fn schneidet(a: &Rechteck, b: &Rechteck) -> bool {
    a[0] < b[2] - 1e-6 && b[0] < a[2] - 1e-6 && a[1] < b[3] - 1e-6 && b[1] < a[3] - 1e-6
}

/// Bounds of a `b` × `t` box at (x, z) turned by quarter turns.
pub(super) fn umriss(x: f64, z: f64, grad: f64, b: f64, t: f64) -> Rechteck {
    let quer = (grad.rem_euclid(180.0) - 90.0).abs() < 1.0;
    let (hx, hz) = if quer { (t, b) } else { (b, t) };
    [x - hx * 0.5, z - hz * 0.5, x + hx * 0.5, z + hz * 0.5]
}

impl Laden {
    pub fn neu(raum: &Raum, art: &str) -> Self {
        let [x0, z0, x1, z1] = raum.raum;
        let tx = raum.tuer[0];
        let tief = EINGANG_TIEF.min((z1 - z0) * 0.6);
        let halb = EINGANG.min((x1 - x0) * 0.22).max(raum.tuer[2] * 0.5 + 0.1);
        let mut wege = vec![[tx - halb, z0, tx + halb, z0 + tief]];
        for [x, z] in &raum.gaenge {
            // The door hangs in a wall: free floor on the side of this room.
            let quer = *x <= x0 || *x >= x1;
            let (hx, hz) = if quer {
                (TUER_TIEF, TUER_HALB)
            } else {
                (TUER_HALB, TUER_TIEF)
            };
            wege.push([
                (x - hx).max(x0),
                (z - hz).max(z0),
                (x + hx).min(x1),
                (z + hz).min(z1),
            ]);
        }
        if raum.gaenge.is_empty() && x1 - x0 < HALLE_B {
            let cx = (x0 + x1) * 0.5;
            wege.push([cx - FLUR, z1 - FLUR_TIEF, cx + FLUR, z1]);
        }
        Laden {
            raum: raum.clone(),
            wege,
            koerper: Vec::new(),
            hoch: Vec::new(),
            plan: Plan {
                art: art.into(),
                raum: raum.raum,
                boden: raum.boden,
                tuer: raum.tuer,
                moebel: Vec::new(),
                faecher: Vec::new(),
                kassen: Vec::new(),
                kabinen: Vec::new(),
                koerbe: Vec::new(),
                orte: Vec::new(),
                sitze: Vec::new(),
                weitere: Vec::new(),
            },
        }
    }

    /// Reserves a box and `vorn` metres of walking space in front of it if both are free.
    pub fn frei(&mut self, x: f64, z: f64, grad: f64, b: f64, t: f64, vorn: f64) -> bool {
        let k = umriss(x, z, grad, b, t);
        let (wx, wz) = gedreht(x, z, grad, 0.0, -(t + vorn) * 0.5);
        let weg = umriss(wx, wz, grad, b, vorn);
        let r = self.raum.raum;
        let innen = |a: &Rechteck| {
            a[0] >= r[0] - 1e-6 && a[1] >= r[1] - 1e-6 && a[2] <= r[2] + 1e-6 && a[3] <= r[3] + 1e-6
        };
        let geht = innen(&k)
            && (vorn <= 0.0 || innen(&weg))
            && !self.koerper.iter().any(|o| schneidet(o, &k))
            && !self.wege.iter().any(|o| schneidet(o, &k))
            && (vorn <= 0.0 || !self.koerper.iter().any(|o| schneidet(o, &weg)));
        if !geht {
            return false;
        }
        self.koerper.push(k);
        if vorn > 0.0 {
            self.wege.push(weg);
        }
        let begehbar = self.begehbar();
        if !begehbar {
            self.koerper.pop();
            if vorn > 0.0 {
                self.wege.pop();
            }
        }
        begehbar
    }

    /// Whether one still gets from the door to the floor in front of everything.
    pub(super) fn begehbar(&self) -> bool {
        let da = Wege::neu(self.raum.raum, self.raum.tuer[0], &self.koerper);
        self.wege
            .iter()
            .all(|w| da.nah((w[0] + w[2]) * 0.5, (w[1] + w[3]) * 0.5, 0.35))
    }

    /// Puts furniture down; false if there is no room for it.
    pub fn stelle(&mut self, bau: &Bau, x: f64, z: f64, grad: f64, bedient: bool) -> bool {
        if !self.frei(x, z, grad, bau.b, bau.t, GANG) {
            return false;
        }
        let m = moebel(bau, x, z, grad);
        let neu = faecher(bau, &m, self.raum.boden).into_iter();
        self.plan.faecher.extend(neu.map(|f| Fach { bedient, ..f }));
        self.plan.moebel.push(m);
        true
    }

    pub fn box_moebel(&mut self, form: &str, x: f64, z: f64, grad: f64, masse: [f64; 3]) {
        self.plan.moebel.push(Moebel {
            form: form.into(),
            x,
            z,
            grad,
            b: masse[0],
            t: masse[1],
            h: masse[2],
            boeden: Vec::new(),
        });
    }

    /// Places along the walls for boxes `b` wide and `t` deep: left, back, right.
    pub fn wandplaetze(&self, b: f64, t: f64) -> Vec<[f64; 3]> {
        let [x0, z0, x1, z1] = self.raum.raum;
        let mut out = Vec::new();
        let reihe = |von: f64, bis: f64| {
            let n = ((bis - von) / (b + LUFT)).floor() as usize;
            (0..n).map(move |i| bis - (i as f64 + 0.5) * (b + LUFT))
        };
        let mut links: Vec<_> = reihe(z0, z1).map(|z| [x0 + t * 0.5, z, 270.0]).collect();
        links.reverse();
        out.extend(links);
        let mut hinten: Vec<_> = reihe(x0, x1).map(|x| [x, z1 - t * 0.5, 0.0]).collect();
        hinten.reverse();
        out.extend(hinten);
        out.extend(reihe(z0, z1).map(|z| [x1 - t * 0.5, z, 90.0]));
        out
    }

    /// Side with more room beside the door: -1 = left.
    pub fn seite(&self) -> f64 {
        let [x0, _, x1, _] = self.raum.raum;
        let tx = self.raum.tuer[0];
        if tx - x0 >= x1 - tx { -1.0 } else { 1.0 }
    }

    /// Up to `n` pieces along the walls; returns how many found a place.
    pub fn an_die_wand(&mut self, bau: &Bau, n: usize) -> usize {
        let mut da = 0;
        for [x, z, grad] in self.wandplaetze(bau.b, bau.t) {
            if da == n {
                break;
            }
            da += usize::from(self.stelle(bau, x, z, grad, false));
        }
        da
    }

    /// Double rows down the middle of the room.
    pub fn inseln(&mut self, bau: &Bau, n: usize) {
        let [x0, z0, x1, z1] = self.raum.raum;
        let platz = x1 - x0 - 2.0 * (REGAL_T + GANG);
        let raster = 2.0 * bau.t + GANG + 0.35;
        let reihen = ((platz + GANG + 0.35) / raster).floor().max(0.0) as usize;
        let links = (x0 + x1) * 0.5 - (reihen as f64 - 1.0) * 0.5 * raster;
        let mut da = 0;
        for reihe in 0..reihen {
            let x = links + reihe as f64 * raster;
            let mut z = z1 - REGAL_T - GANG - bau.b * 0.5;
            while z - bau.b * 0.5 > z0 + EINGANG_TIEF && da < n {
                // Both sides or none: a single one would show its back.
                let stand = (self.koerper.len(), self.wege.len(), self.plan.clone());
                let links = self.stelle(bau, x - bau.t * 0.5, z, 90.0, false);
                if links && self.stelle(bau, x + bau.t * 0.5, z, 270.0, false) {
                    da += 2;
                } else if links {
                    self.koerper.truncate(stand.0);
                    self.wege.truncate(stand.1);
                    self.plan = stand.2;
                }
                z -= bau.b + LUFT;
            }
        }
    }

    /// Furniture and big devices on show: along the walls, then in rows down the middle.
    pub fn ausstellen(&mut self, waren: &[&Ware]) {
        let mut vergeblich = 0;
        for w in waren {
            let Some(a) = moebel_angebot::angebot(&w.id) else {
                continue;
            };
            let (b, t) = (a.breite.max(0.5) + 0.1, a.tiefe.max(0.3) + 0.06);
            if vergeblich >= VERGEBLICH {
                return;
            }
            let Some([x, z, grad]) = self.freier_platz(b, t, a.montage == "wand") else {
                vergeblich += 1;
                continue;
            };
            let haengt = a.montage == "wand";
            let y = if haengt { 1.0 } else { 0.06 };
            if !haengt {
                self.box_moebel("podest", x, z, grad, [b, t, 0.06]);
            }
            self.plan.faecher.push(Fach {
                x,
                y: self.raum.boden + y,
                z,
                grad,
                breite: b,
                tiefe: t,
                hoehe: a.hoehe,
                art: "schau".into(),
                neig: 0.0,
                ware: w.id.clone(),
                bedient: false,
                platz: 1,
            });
        }
    }

    /// Finds and reserves a place for a box on show.
    pub fn freier_platz(&mut self, b: f64, t: f64, nur_wand: bool) -> Option<[f64; 3]> {
        let mut orte = self.wandplaetze(b, t);
        let [x0, z0, x1, z1] = self.raum.raum;
        let mut x = x0 + 2.6;
        while !nur_wand && x < x1 - 2.0 {
            let mut z = z0 + 2.4;
            while z < z1 - 2.0 {
                orte.push([x, z, 0.0]);
                z += 0.4;
            }
            x += 0.4;
        }
        orte.into_iter()
            .find(|&[x, z, grad]| self.frei(x, z, grad, b, t, 0.9))
    }
}
