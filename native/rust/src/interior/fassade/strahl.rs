//! Rays against many triangles: a tree of boxes, both sides of a triangle count.

use super::{V3, dot, kreuz, minus};

/// Triangles per leaf.
const BLATT: usize = 4;
const KNAPP: f64 = 1e-9;

struct Dreieck {
    a: V3,
    kanten: [V3; 2],
    teil: u8,
}

struct Kasten {
    lo: V3,
    hi: V3,
    /// Leaf: triangles `[ab, bis)`; else the children `ab` and `bis`.
    ab: usize,
    bis: usize,
    blatt: bool,
}

#[derive(Default)]
pub struct Baum {
    dreiecke: Vec<Dreieck>,
    kaesten: Vec<Kasten>,
}

impl Baum {
    /// `teil` of every triangle comes back with a hit.
    pub fn neu(quelle: &[([V3; 3], u8)]) -> Baum {
        let mut out = Baum::default();
        if quelle.is_empty() {
            return out;
        }
        let mitte = |t: &[V3; 3], k: usize| t[0][k] + t[1][k] + t[2][k];
        let mut reihe: Vec<usize> = (0..quelle.len()).collect();
        // (range, place of the box)
        out.kaesten.push(huelle(quelle, &reihe));
        let mut offen = vec![(0, reihe.len(), 0)];
        while let Some((ab, bis, platz)) = offen.pop() {
            if bis - ab <= BLATT {
                let k = &mut out.kaesten[platz];
                (k.ab, k.bis, k.blatt) = (ab, bis, true);
                continue;
            }
            let k = &out.kaesten[platz];
            let weite = minus(k.hi, k.lo);
            let achse = (0..3).max_by(|&a, &b| weite[a].total_cmp(&weite[b]));
            let achse = achse.unwrap_or(0);
            let halb = (bis - ab) / 2;
            reihe[ab..bis].select_nth_unstable_by(halb, |&i, &j| {
                mitte(&quelle[i].0, achse).total_cmp(&mitte(&quelle[j].0, achse))
            });
            let links = out.kaesten.len();
            out.kaesten.push(huelle(quelle, &reihe[ab..ab + halb]));
            out.kaesten.push(huelle(quelle, &reihe[ab + halb..bis]));
            let k = &mut out.kaesten[platz];
            (k.ab, k.bis) = (links, links + 1);
            offen.push((ab, ab + halb, links));
            offen.push((ab + halb, bis, links + 1));
        }
        out.dreiecke = reihe
            .iter()
            .map(|&i| {
                let ([a, b, c], teil) = quelle[i];
                Dreieck {
                    a,
                    kanten: [minus(b, a), minus(c, a)],
                    teil,
                }
            })
            .collect();
        out
    }

    /// Distance and part of the first triangle from `von` along the unit vector `weg`, at
    /// most `weit` away.
    pub fn treffer(&self, von: V3, weg: V3, weit: f64) -> Option<(f64, u8)> {
        let mut best: Option<(f64, u8)> = None;
        self.besuchen(von, weg, weit, |t, teil| {
            // Of two faces in one place the lower part wins, whatever the order.
            let naeher = best.is_none_or(|(b, alt)| t < b - 1e-6 || (t < b + 1e-6 && teil < alt));
            if naeher {
                best = Some((t, teil));
            }
            best.map_or(weit, |b| b.0)
        });
        best
    }

    /// Is there any triangle from `von` along `weg`?
    pub fn versperrt(&self, von: V3, weg: V3) -> bool {
        let mut ja = false;
        self.besuchen(von, weg, f64::INFINITY, |_, _| {
            ja = true;
            f64::NEG_INFINITY
        });
        ja
    }

    /// Calls `treffer` with distance and part of the triangles hit; it returns how far the
    /// search still goes.
    fn besuchen(&self, von: V3, weg: V3, weit: f64, mut treffer: impl FnMut(f64, u8) -> f64) {
        if self.kaesten.is_empty() {
            return;
        }
        let mut grenze = weit;
        let kehr = weg.map(|w| 1.0 / w);
        let mut stapel = [0usize; 64];
        let mut n = 1;
        while n > 0 && grenze >= 0.0 {
            n -= 1;
            let k = &self.kaesten[stapel[n]];
            if !k.trifft(von, kehr, grenze) {
                continue;
            }
            if !k.blatt {
                (stapel[n], stapel[n + 1]) = (k.ab, k.bis);
                n += 2;
                continue;
            }
            for d in &self.dreiecke[k.ab..k.bis] {
                if let Some(t) = d.schnitt(von, weg).filter(|t| *t <= grenze + 1e-6) {
                    grenze = treffer(t, d.teil);
                }
            }
        }
    }
}

fn huelle(quelle: &[([V3; 3], u8)], reihe: &[usize]) -> Kasten {
    let mut lo = [f64::INFINITY; 3];
    let mut hi = [f64::NEG_INFINITY; 3];
    for p in reihe.iter().flat_map(|&i| quelle[i].0) {
        for k in 0..3 {
            lo[k] = lo[k].min(p[k]);
            hi[k] = hi[k].max(p[k]);
        }
    }
    Kasten {
        lo,
        hi,
        ab: 0,
        bis: 0,
        blatt: false,
    }
}

impl Kasten {
    fn trifft(&self, von: V3, kehr: V3, grenze: f64) -> bool {
        let (mut nah, mut fern) = (0.0f64, grenze + 1e-6);
        for k in 0..3 {
            if kehr[k].is_infinite() {
                if von[k] < self.lo[k] - KNAPP || von[k] > self.hi[k] + KNAPP {
                    return false;
                }
                continue;
            }
            let a = (self.lo[k] - von[k]) * kehr[k];
            let b = (self.hi[k] - von[k]) * kehr[k];
            nah = nah.max(a.min(b) - KNAPP);
            fern = fern.min(a.max(b) + KNAPP);
        }
        nah <= fern
    }
}

impl Dreieck {
    fn schnitt(&self, von: V3, weg: V3) -> Option<f64> {
        let [e1, e2] = self.kanten;
        let h = kreuz(weg, e2);
        let det = dot(e1, h);
        if det.abs() < 1e-12 {
            return None;
        }
        let s = minus(von, self.a);
        let u = dot(s, h) / det;
        let q = kreuz(s, e1);
        let v = dot(weg, q) / det;
        let rand = 1e-7;
        if u < -rand || v < -rand || u + v > 1.0 + rand {
            return None;
        }
        let t = dot(e2, q) / det;
        (t > 1e-6).then_some(t)
    }
}
