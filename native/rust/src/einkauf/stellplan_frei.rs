//! Places for furniture models of any size (`ausstattung.rs`): fine steps along the walls, what
//! stands free in the room, and where a wall has space for a picture.

use super::auslage::gedreht;
use super::stellplan::{Laden, TUER_HALB, schneidet, umriss};
use super::wege::Rechteck;

/// Step of the places tried along a wall (m).
const SCHRITT: f64 = 0.1;
/// Between two pictures (m).
const BILD_ABSTAND: f64 = 1.6;

impl Laden {
    /// Like [`Self::frei`] with `neben` metres of floor on both long sides; at a wall one side
    /// is enough.
    pub fn frei_beidseits(&mut self, at: [f64; 3], b: f64, t: f64, neben: f64) -> bool {
        let [x, z, grad] = at;
        let [x0, z0, x1, z1] = self.raum.raum;
        let k = umriss(x, z, grad, b, t);
        let innen = k[0] >= x0 && k[1] >= z0 && k[2] <= x1 && k[3] <= z1;
        let gaenge: Vec<Rechteck> = [-0.5, 0.5]
            .map(|s| {
                let (wx, wz) = gedreht(x, z, grad, 0.0, s * (t + neben));
                let w = umriss(wx, wz, grad, b, neben);
                [w[0].max(x0), w[1].max(z0), w[2].min(x1), w[3].min(z1)]
            })
            .into_iter()
            .filter(|w| (w[2] - w[0]).min(w[3] - w[1]) >= neben * 0.8)
            .collect();
        let stoert = |a: &Rechteck, alle: &[Rechteck]| alle.iter().any(|o| schneidet(o, a));
        if !innen
            || gaenge.is_empty()
            || stoert(&k, &self.koerper)
            || stoert(&k, &self.wege)
            || gaenge.iter().any(|g| stoert(g, &self.koerper))
        {
            return false;
        }
        let n = self.wege.len();
        self.koerper.push(k);
        self.wege.extend(gaenge);
        let begehbar = self.begehbar();
        if !begehbar {
            self.koerper.pop();
            self.wege.truncate(n);
        }
        begehbar
    }

    /// Notes how high something stands against its wall ([`Self::wandflaechen`]).
    pub fn merke_hoehe(&mut self, at: [f64; 3], b: f64, t: f64, hoehe: f64) {
        self.hoch.push((umriss(at[0], at[1], at[2], b, t), hoehe));
    }

    /// Places for pictures on the side and back walls: no door and nothing higher than
    /// `hoehe` in front of them.
    pub fn wandflaechen(&self, hoehe: f64) -> Vec<[f64; 3]> {
        const BREIT: f64 = 1.1;
        const TIEF: f64 = 0.1;
        let mut out: Vec<[f64; 3]> = Vec::new();
        for [x, z, grad] in self.wandplaetze_fein(BREIT, TIEF) {
            let flaeche = umriss(x, z, grad, BREIT, TIEF);
            let verdeckt = |(k, h): &(Rechteck, f64)| *h > hoehe && schneidet(k, &flaeche);
            let tuer = |g: &[f64; 2]| (g[0] - x).hypot(g[1] - z) < BREIT * 0.5 + TUER_HALB;
            let nah = |o: &[f64; 3]| (o[0] - x).hypot(o[1] - z) < BILD_ABSTAND;
            if !self.hoch.iter().any(verdeckt)
                && !self.raum.gaenge.iter().any(tuer)
                && !out.iter().any(nah)
            {
                let (wx, wz) = gedreht(x, z, grad, 0.0, TIEF * 0.5);
                out.push([wx, wz, grad]);
            }
        }
        out
    }

    /// Every place along the walls for a box `b` wide and `t` deep: left, back, right.
    pub fn wandplaetze_fein(&self, b: f64, t: f64) -> Vec<[f64; 3]> {
        let [x0, z0, x1, z1] = self.raum.raum;
        let reihe = |von: f64, bis: f64| {
            let n = ((bis - von - b) / SCHRITT + 1e-6).floor();
            let n = if n < 0.0 { 0 } else { n as usize + 1 };
            (0..n).map(move |i| bis - b * 0.5 - i as f64 * SCHRITT)
        };
        let links = reihe(z0, z1).map(|z| [x0 + t * 0.5, z, 270.0]);
        let hinten = reihe(x0, x1).map(|x| [x, z1 - t * 0.5, 0.0]);
        let rechts = reihe(z0, z1).map(|z| [x1 - t * 0.5, z, 90.0]);
        links.chain(hinten).chain(rechts).collect()
    }
}
