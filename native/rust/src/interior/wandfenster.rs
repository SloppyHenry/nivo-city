//! Outer walls of a home with the windows of its facade ([`Ausblick`]). Every window keeps
//! its wall, order, share of the wall, shape and bars; the size follows the clear height.
//! The rooms stay as they are: a window that would sit on an inner wall moves beside it, and
//! a window band runs on behind it.

use super::ausblick::{Fassadenfenster, HINTEN, LINKS, RECHTS, VORN};
use super::fensterbau::{einbauen, laenge, mauer};
use super::grundriss::{Grundriss, T};
use super::layout::PARTITION;

/// Least wall between a window and a corner, an inner wall or the next window.
const RAND: f64 = 0.1;
/// Wall between windows that had to move together, if there is room.
const ABSTAND: f64 = 0.5;
/// Shortest piece of wall that takes a window, and its least width there.
const KLEIN: f64 = 0.35;
/// Width of the balcony door in a window band.
const BALKONTUER: f64 = 1.2;
/// Wall above the highest window.
const STURZ: f64 = 0.12;
/// A window in the plan.
#[derive(Clone, Debug, PartialEq)]
pub struct Platz {
    pub wand: usize,
    /// From where to where along the wall (plan x or z) and in height.
    pub lage: [f64; 2],
    pub hoehe: [f64; 2],
    pub sprossen: [usize; 2],
    pub tuer: bool,
    pub bogen: bool,
    pub rahmen: usize,
}

pub type Strecke = [f64; 2];

/// Builds the four outer walls of the current level with the windows `liste`. `tuer`: opening
/// of the entrance in the front wall; `versperrt`: (wall, stretch) without windows (stairs).
pub fn waende(
    g: &mut Grundriss,
    liste: &[Fassadenfenster],
    tuer: Option<Strecke>,
    versperrt: &[(usize, Strecke)],
) {
    for wand in [VORN, RECHTS, HINTEN, LINKS] {
        let mut zu: Vec<Strecke> = versperrt
            .iter()
            .filter(|v| v.0 == wand)
            .map(|v| v.1)
            .collect();
        zu.extend(innenwaende(g, wand));
        let eingang = tuer.filter(|_| wand == VORN);
        zu.extend(eingang);
        let hier: Vec<&Fassadenfenster> = liste.iter().filter(|f| f.wand == wand).collect();
        let plaetze = verteilen(g, wand, &hier, &zu);
        let mut loecher: Vec<(Strecke, Strecke)> =
            plaetze.iter().map(|p| (p.lage, p.hoehe)).collect();
        if let Some(e) = eingang {
            loecher.push((e, [g.y0(), g.y0() + g.m.tuer_h]));
        }
        mauer(g, wand, &loecher);
        for p in plaetze {
            einbauen(g, &p);
            g.fenster.push(p);
        }
    }
}

/// Where inner walls of this level meet the outer wall `wand`.
fn innenwaende(g: &Grundriss, wand: usize) -> Vec<Strecke> {
    let (y0, y1) = (g.y0(), g.y1());
    g.blocks
        .iter()
        .filter(|b| b.role == PARTITION && b.max[1] > y0 + 0.01 && b.min[1] < y1 - 0.01)
        .filter(|b| match wand {
            VORN => b.min[2] < T + 0.02,
            HINTEN => b.max[2] > g.tiefe - T - 0.02,
            LINKS => b.min[0] < T + 0.02,
            _ => b.max[0] > g.breite - T - 0.02,
        })
        .map(|b| {
            if wand == VORN || wand == HINTEN {
                [b.min[0], b.max[0]]
            } else {
                [b.min[2], b.max[2]]
            }
        })
        .collect()
}

/// The stretches of a wall between `zu` that take windows.
fn freie(len: f64, zu: &[Strecke]) -> Vec<Strecke> {
    let mut zu = zu.to_vec();
    zu.sort_by(|a, b| a[0].total_cmp(&b[0]));
    let mut out = Vec::new();
    let mut at = T;
    for [l, r] in zu {
        out.push([at + RAND, l - RAND]);
        at = at.max(r);
    }
    out.push([at + RAND, len - T - RAND]);
    out.retain(|[l, r]| r - l >= KLEIN);
    out
}

/// Windows one above the other: they move together.
struct Saeule {
    mitte: f64,
    breite: f64,
    plaetze: Vec<Platz>,
}

fn verteilen(g: &Grundriss, wand: usize, liste: &[&Fassadenfenster], zu: &[Strecke]) -> Vec<Platz> {
    let len = laenge(g, wand);
    let innen = len - 2.0 * T;
    let mut frei = freie(len, zu);
    if frei.is_empty() {
        frei.push([T + RAND, len - T - RAND]);
    }
    let mut out = Vec::new();
    let mut saeulen: Vec<Vec<Saeule>> = frei.iter().map(|_| Vec::new()).collect();
    let ist_band =
        |f: &&&Fassadenfenster| f.breite >= 2.0 * f.hoehe && f.anteil[1] - f.anteil[0] > 0.5;
    for f in liste.iter().filter(|f| !ist_band(f)) {
        let lage = f.anteil.map(|u| T + innen * u);
        let hoehe = senkrecht(g, f, f.tuer);
        let mitte = (lage[0] + lage[1]) * 0.5;
        let breite = (f.breite * (g.y1() - g.y0())).max(KLEIN);
        let platz = Platz::neu(f, wand, [mitte - breite * 0.5, mitte + breite * 0.5], hoehe);
        let i = strecke_fuer(&frei, &saeulen, mitte, breite);
        let ueber = saeulen[i].iter_mut().find(|s| {
            let nah = (s.mitte - mitte).abs() < (s.breite + breite) * 0.5;
            nah && s
                .plaetze
                .iter()
                .all(|p| p.hoehe[0] >= hoehe[1] - 1e-6 || p.hoehe[1] <= hoehe[0] + 1e-6)
        });
        match ueber {
            Some(s) => {
                let l = (s.mitte - s.breite * 0.5).min(platz.lage[0]);
                let r = (s.mitte + s.breite * 0.5).max(platz.lage[1]);
                (s.mitte, s.breite) = ((l + r) * 0.5, r - l);
                s.plaetze.push(platz);
            }
            None => saeulen[i].push(Saeule {
                mitte,
                breite,
                plaetze: vec![platz],
            }),
        }
    }
    for (strecke, s) in frei.iter().zip(saeulen) {
        out.extend(ruecken(*strecke, s));
    }
    // Bands take what the other windows at their height leave.
    for f in liste.iter().filter(ist_band) {
        let hoehe = senkrecht(g, f, false);
        let hier = out
            .iter()
            .filter(|p: &&Platz| p.hoehe[0] < hoehe[1] - 1e-6 && p.hoehe[1] > hoehe[0] + 1e-6);
        let mut zu = zu.to_vec();
        zu.extend(hier.map(|p| p.lage));
        let lage = f.anteil.map(|u| T + innen * u);
        out.extend(band(f, wand, lage, (g.y0(), hoehe), &freie(len, &zu)));
    }
    out.sort_by(|a, b| a.lage[0].total_cmp(&b.lage[0]));
    out
}

/// The free stretch around `mitte`, else the closest one that still has room beside its
/// `saeulen`.
fn strecke_fuer(frei: &[Strecke], saeulen: &[Vec<Saeule>], mitte: f64, breite: f64) -> usize {
    let kosten = |i: usize| {
        let s = frei[i];
        let voll: f64 = saeulen[i].iter().map(|s| s.breite + ABSTAND).sum();
        let weg = (s[0] - mitte).max(mitte - s[1]).max(0.0);
        let eng = (breite + voll - (s[1] - s[0])).max(0.0);
        weg + 2.0 * eng
    };
    (0..frei.len())
        .min_by(|&a, &b| kosten(a).total_cmp(&kosten(b)))
        .unwrap_or(0)
}

/// Moves the columns apart and into `strecke`, narrower only if they do not fit.
fn ruecken([l, r]: Strecke, mut s: Vec<Saeule>) -> Vec<Platz> {
    s.sort_by(|a, b| a.mitte.total_cmp(&b.mitte));
    let summe: f64 = s.iter().map(|s| s.breite).sum();
    let weit = ((r - l - summe) / (s.len() + 1) as f64).clamp(RAND, ABSTAND);
    // Windows that would touch get a visible piece of wall between them.
    let luecken: Vec<f64> = s
        .windows(2)
        .map(|p| (p[1].mitte - p[1].breite * 0.5) - (p[0].mitte + p[0].breite * 0.5))
        .map(|frei| if frei < RAND { weit } else { RAND })
        .chain([0.0])
        .collect();
    let platz = r - l - luecken.iter().sum::<f64>();
    let k = (platz / summe.max(0.01)).clamp(0.05, 1.0);
    let mut links: Vec<f64> = Vec::new();
    let mut at = l;
    for (s, luecke) in s.iter().zip(&luecken) {
        let x = (s.mitte - s.breite * k * 0.5).max(at);
        links.push(x);
        at = x + s.breite * k + luecke;
    }
    let mut bis = r;
    for (i, x) in links.iter_mut().enumerate().rev() {
        *x = x.min(bis - s[i].breite * k);
        bis = *x - if i > 0 { luecken[i - 1] } else { 0.0 };
    }
    links
        .into_iter()
        .zip(s)
        .flat_map(|(x, s)| {
            let alt = s.mitte - s.breite * 0.5;
            s.plaetze.into_iter().map(move |mut p| {
                p.lage = p.lage.map(|v| x + (v - alt) * k);
                p
            })
        })
        .collect()
}

/// Lower and upper edge on the current level; a balcony door (`tuer`) begins at the floor.
fn senkrecht(g: &Grundriss, f: &Fassadenfenster, tuer: bool) -> Strecke {
    let (y0, oben) = (g.y0(), g.y1() - STURZ);
    let licht = g.y1() - y0;
    let u = if tuer {
        y0
    } else {
        y0 + (f.unten * licht).max(0.0)
    };
    let o = (u + f.hoehe * licht).min(oben);
    [u.min(o - KLEIN), o]
}

/// A window band: over the same share of the wall, interrupted by inner walls, its panes as
/// wide as on the facade. In front of a balcony its first pane is a door.
fn band(
    f: &Fassadenfenster,
    wand: usize,
    [l, r]: Strecke,
    (boden, hoehe): (f64, Strecke),
    frei: &[Strecke],
) -> Vec<Platz> {
    let feld = f.breite / f.hoehe / (f.sprossen[0] + 1) as f64 * (hoehe[1] - hoehe[0]);
    let mut out = Vec::new();
    let stuecke = frei.iter().map(|s| [s[0].max(l), s[1].min(r)]);
    for mut s in stuecke.filter(|s| s[1] - s[0] >= KLEIN) {
        if f.tuer && out.is_empty() {
            let mitte = s[0] + BALKONTUER.min(s[1] - s[0]);
            let mut p = Platz::neu(f, wand, [s[0], mitte], [boden, hoehe[1]]);
            p.sprossen[0] = 0;
            out.push(p);
            s[0] = mitte;
        }
        if s[1] - s[0] < KLEIN {
            continue;
        }
        let mut p = Platz::neu(f, wand, s, hoehe);
        p.tuer = false;
        if f.sprossen[0] > 0 {
            p.sprossen[0] = ((s[1] - s[0]) / feld).round().max(1.0) as usize - 1;
        }
        out.push(p);
    }
    out
}

impl Platz {
    /// A plain pane without a counterpart on the facade.
    pub fn glatt(wand: usize, lage: Strecke, hoehe: Strecke) -> Platz {
        Platz {
            wand,
            lage,
            hoehe,
            sprossen: [0, 0],
            tuer: false,
            bogen: false,
            rahmen: 0,
        }
    }

    fn neu(f: &Fassadenfenster, wand: usize, lage: Strecke, hoehe: Strecke) -> Platz {
        Platz {
            wand,
            lage,
            hoehe,
            sprossen: f.sprossen,
            tuer: f.tuer,
            bogen: f.bogen,
            rahmen: f.rahmen,
        }
    }
}

#[cfg(test)]
#[path = "wandfenster_tests.rs"]
mod tests;
