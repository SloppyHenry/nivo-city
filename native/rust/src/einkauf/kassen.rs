//! Tills, service counters, baskets and fitting rooms of a furnished sales room.

use super::auslage::gedreht;
use super::plan::{Fach, Kasse};
use super::regale::{GANG, REGAL_B, REGAL_T, THEKE, WANDREGAL, faecher, moebel};
use super::stellplan::{EINGANG, EINGANG_TIEF, Laden};
use crate::leben::geschaeft::Art;

const KABINE: f64 = 1.1;

impl Laden {
    /// One till with a counter; where it fits: beside the door, else along the walls.
    pub fn kassentheke(&mut self) {
        const B: f64 = 1.2;
        const T: f64 = 0.6;
        const HINTEN: f64 = 0.6;
        let [x0, z0, x1, z1] = self.raum.raum;
        let s = self.seite();
        let tx = self.raum.tuer[0];
        let neben = EINGANG + B * 0.5 + 0.05;
        let wand = |s: f64| {
            if s < 0.0 {
                (x0 + HINTEN + T * 0.5, 270.0)
            } else {
                (x1 - HINTEN - T * 0.5, 90.0)
            }
        };
        let vorn = z0 + HINTEN + T * 0.5;
        let mut orte = Vec::new();
        if z1 - z0 > 4.5 {
            orte.push((tx + s * neben, vorn, 180.0));
            orte.push((tx - s * neben, vorn, 180.0));
        }
        for tiefe in [B * 0.5 + 0.1, (z1 - z0) * 0.5, z1 - z0 - B * 0.5 - 0.1] {
            for s in [s, -s] {
                let (x, grad) = wand(s);
                orte.push((x, z0 + tiefe, grad));
            }
        }
        for (x, z, grad) in orte {
            // The staff needs the floor behind the counter.
            let (hx, hz) = gedreht(x, z, grad, 0.0, HINTEN * 0.5);
            if self.frei(hx, hz, grad, B, T + HINTEN, GANG) {
                self.box_moebel("kasse", x, z, grad, [B, T, 0.98]);
                self.kasse("theke", x, z, grad, T * 0.5);
                return;
            }
        }
    }

    pub fn kasse(&mut self, art: &str, x: f64, z: f64, grad: f64, halb: f64) {
        let kunde = gedreht(x, z, grad, 0.0, -halb - 0.45);
        let personal = gedreht(x, z, grad, 0.0, halb + 0.32);
        self.plan.kassen.push(Kasse {
            art: art.into(),
            x,
            z,
            grad,
            kunde: [kunde.0, kunde.1, (grad + 180.0).rem_euclid(360.0)],
            personal: (art != "sb").then_some([personal.0, personal.1, grad]),
        });
    }

    /// A row of belts on one side of the way in, self-service tills on the other.
    pub fn kassenzone(&mut self) {
        let z0 = self.raum.raum[1];
        let tx = self.raum.tuer[0];
        let s = self.seite();
        for i in 0..2 {
            let x = tx + s * (EINGANG + 1.6 + f64::from(i) * 2.6);
            let grad = if s < 0.0 { 270.0 } else { 90.0 };
            // The belt runs into the shop, the customer walks past on the side of the door.
            let z = z0 + 1.9;
            let (hx, hz) = gedreht(x, z, grad, 0.0, 0.35);
            if self.frei(hx, hz, grad, 2.2, 1.4, GANG) {
                self.box_moebel("band", x, z, grad, [2.2, 0.7, 0.85]);
                self.kasse("band", x, z, grad, 0.35);
            }
        }
        for i in 0..2 {
            let x = tx - s * (EINGANG + 0.6 + f64::from(i) * 1.1);
            if self.frei(x, z0 + 0.3, 180.0, 0.7, 0.5, GANG) {
                self.box_moebel("sb", x, z0 + 0.3, 180.0, [0.6, 0.5, 1.45]);
                self.kasse("sb", x, z0 + 0.3, 180.0, 0.25);
            }
        }
    }

    /// Baskets or carts beside the way in.
    pub fn koerbe(&mut self, art: &Art) {
        if art.koerbe.is_empty() {
            return;
        }
        let [_, z0, _, _] = self.raum.raum;
        let tx = self.raum.tuer[0];
        let (b, t) = if art.koerbe == "wagen" {
            (0.65, 1.6)
        } else {
            (0.5, 0.4)
        };
        let s = -self.seite();
        for (s, extra) in [(s, 0.0), (-s, 0.0), (s, 2.3), (-s, 1.4)] {
            let x = tx + s * (EINGANG + b * 0.5 + 0.05 + extra);
            for tiefe in [t * 0.5 + 0.05, 1.7 + t * 0.5] {
                let z = z0 + tiefe;
                if self.frei(x, z, 180.0, b, t, 0.7) {
                    self.box_moebel(&format!("stapel_{}", art.koerbe), x, z, 180.0, [b, t, 1.0]);
                    let (kx, kz) = gedreht(x, z, 180.0, 0.0, -t * 0.5 - 0.4);
                    self.plan.koerbe.push([kx, kz, 0.0]);
                    return;
                }
            }
        }
    }

    /// Fitting rooms along the back wall, open to the front.
    pub fn umkleiden(&mut self, wie_viele: usize) {
        for [x, z, grad] in self.wandplaetze(KABINE, KABINE).into_iter().rev() {
            if self.plan.kabinen.len() >= wie_viele {
                return;
            }
            if self.frei(x, z, grad, KABINE, KABINE, GANG) {
                self.box_moebel("kabine", x, z, grad, [KABINE, KABINE, 2.1]);
                self.plan.kabinen.push([x, z, grad]);
            }
        }
    }

    /// The service counter along the side wall away from the door, shelves behind it.
    pub fn bedientheke(&mut self) {
        const GASSE: f64 = 0.75;
        let [x0, z0, x1, z1] = self.raum.raum;
        let s = self.seite();
        let (wand, grad) = if s < 0.0 { (x0, 270.0) } else { (x1, 90.0) };
        let weg = |d: f64| wand - s * d;
        let laenge = (z1 - z0 - 0.4).min(5.2);
        let n = (laenge / THEKE.b).floor().max(1.0) as usize;
        let tief = REGAL_T + GASSE + THEKE.t;
        // Beside the way in, else behind it; as long as the room allows.
        let mut wahl = None;
        for n in (2..=n).rev() {
            let b = n as f64 * THEKE.b;
            for von in [z0 + 0.1, z0 + EINGANG_TIEF + 0.05] {
                let mitte = von + b * 0.5;
                if wahl.is_none() && self.frei(weg(tief * 0.5), mitte, grad, b, tief, GANG) {
                    wahl = Some((n, von));
                }
            }
        }
        let Some((n, von)) = wahl else {
            return self.kassentheke();
        };
        for i in 0..n {
            let z = von + (i as f64 + 0.5) * THEKE.b;
            let x = weg(REGAL_T + GASSE + THEKE.t * 0.5);
            if i == 0 {
                self.box_moebel("kasse", x, z, grad, [THEKE.b, THEKE.t, 0.98]);
                self.kasse("theke", x, z, grad, THEKE.t * 0.5);
                continue;
            }
            let m = moebel(&THEKE, x, z, grad);
            let neu = faecher(&THEKE, &m, self.raum.boden).into_iter();
            self.plan
                .faecher
                .extend(neu.map(|f| Fach { bedient: true, ..f }));
            self.plan.moebel.push(m);
        }
        let hinten = (n as f64 * THEKE.b / REGAL_B).floor() as usize;
        for i in 0..hinten {
            let z = von + (i as f64 + 0.5) * REGAL_B;
            let m = moebel(&WANDREGAL, weg(REGAL_T * 0.5), z, grad);
            let neu = faecher(&WANDREGAL, &m, self.raum.boden).into_iter();
            self.plan
                .faecher
                .extend(neu.map(|f| Fach { bedient: true, ..f }));
            self.plan.moebel.push(m);
        }
    }
}
