//! Compares the design of a window from both sides: size of the visible pane, number of
//! bars, shape (arch), and whether a balcony in front of it has a door behind it.

use super::fenster::Fenster;
use super::haus::{Haus, quer};
use super::{OBEN, V3, dot, mal, plus};

/// Half a voxel, so a bar of 0.125 m covers at least one row.
const SCHRITT: f64 = 0.0625;
/// Rays start this far in front of the facade and behind the pane (wall 0.25 m).
const DAVOR: f64 = 0.6;
const DAHINTER: f64 = 0.7;
/// Indoors the game turns every pane into clear glass (`InteriorLook`), so from there the
/// bars and frames up to this far behind the pane are visible as well.
const HINDURCH: f64 = 0.55;
/// A row or column this much covered is a bar.
const SPROSSE: f64 = 0.8;
/// Differences below one voxel are not visible in the voxel style.
const GLEICH: f64 = 0.26;
/// The pane fills this much less of its frame: another shape (arch, steps).
const FORM: f64 = 0.15;
/// A balcony is at least this deep; cornices and window sills are not.
const BALKON: f64 = 0.75;
/// A balcony door may be this far from the window. At this height it is open, while window
/// sills are higher; glazed doors have a rail further up (0.7 m).
const REICHWEITE: f64 = 4.0;
const HUEFTE: f64 = 0.35;
/// Lower edge of a balcony door above the floor (threshold).
const SCHWELLE: f64 = 0.4;

/// A window as seen from one side.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Bild {
    /// Width and height of the visible pane (m).
    pub groesse: [f64; 2],
    /// Upright and lying bars.
    pub sprossen: [usize; 2],
    /// Share of glass between the bars; less than 1 with an arch.
    pub fuellung: f64,
}

impl Bild {
    pub fn bogen(&self) -> bool {
        self.fuellung < 1.0 - FORM
    }
}

pub fn von_aussen(haus: &Haus, w: &Fenster) -> Bild {
    seite(haus, w, w.n, DAVOR, 0.0)
}

pub fn von_innen(haus: &Haus, w: &Fenster) -> Bild {
    seite(haus, w, mal(w.n, -1.0), DAHINTER, HINDURCH)
}

/// Colour of the bars, else of the frame around the pane ([`Haus::farbe`]).
pub fn rahmen(haus: &Haus, w: &Fenster) -> usize {
    let mut zahl = [[0_usize; 3]; 2];
    let punkte = |k: usize| {
        let n = ((w.hi[k] - w.lo[k]) / SCHRITT).round() as i32;
        (-1..=n).map(move |i| (w.lo[k] + (f64::from(i) + 0.5) * SCHRITT, i < 0 || i == n))
    };
    for (x, rand_x) in punkte(0) {
        for (y, rand_y) in punkte(1) {
            let p = plus(w.punkt(x, y), w.n, DAVOR);
            // Only what lies about as deep as the pane; a wall further out is no frame.
            if let Some((t, f)) = haus.farbe(p, mal(w.n, -1.0), DAVOR + 0.01)
                && t > DAVOR - 0.3
            {
                zahl[usize::from(rand_x || rand_y)][usize::from(f).min(2)] += 1;
            }
        }
    }
    let quelle = if zahl[0].iter().sum::<usize>() >= 4 {
        zahl[0]
    } else {
        zahl[1]
    };
    (0..3).rev().max_by_key(|&i| quelle[i]).unwrap_or(0)
}

/// Reaches down to the floor.
pub fn bodentief(haus: &Haus, w: &Fenster) -> bool {
    w.lo[1] <= haus.boeden[w.etage] + SCHWELLE
}

/// Is there a floor to stand on in front of an upper window?
pub fn am_balkon(haus: &Haus, w: &Fenster) -> bool {
    let boden = haus.boeden[w.etage];
    let oben = w.lo[1].max(boden) + 0.3;
    w.etage > 0
        && [0.4, BALKON].into_iter().all(|d| {
            let p = plus(plus(davor(w, 0.0), w.n, d), OBEN, oben);
            let tief = haus.wand(p, mal(OBEN, -1.0), oben - boden + 0.4).0;
            (oben - tief - boden).abs() <= 0.3
        })
}

/// What differs between inside and outside, by the names in `liste.rs`.
pub fn vergleich(haus: &Haus, w: &Fenster, aussen: &Bild) -> Vec<&'static str> {
    let innen = von_innen(haus, w);
    let mut out = Vec::new();
    if (0..2).any(|k| (aussen.groesse[k] - innen.groesse[k]).abs() >= GLEICH) {
        out.push("groesse");
    } else if (aussen.fuellung - innen.fuellung).abs() > FORM {
        out.push("form");
    }
    if aussen.sprossen != innen.sprossen {
        out.push("sprossen");
    }
    if am_balkon(haus, w) && !bodentief(haus, w) && !tuer_daneben(haus, w) {
        out.push("balkon_ohne_tuer");
    }
    out
}

/// The window as a picture of open (pane) and covered cells, seen from `s` at the distance
/// `weit`; `durch` meters behind the pane still count.
fn seite(haus: &Haus, w: &Fenster, s: V3, weit: f64, durch: f64) -> Bild {
    let zahl = |k: usize| (((w.hi[k] - w.lo[k]) / SCHRITT).round() as usize).max(1);
    let (spalten, reihen) = (zahl(0), zahl(1));
    let hin = mal(s, -1.0);
    let offen: Vec<Vec<bool>> = (0..spalten)
        .map(|i| {
            let x = w.lo[0] + (i as f64 + 0.5) * SCHRITT;
            (0..reihen)
                .map(|k| {
                    let y = w.lo[1] + (k as f64 + 0.5) * SCHRITT;
                    let p = plus(w.punkt(x, y), s, weit);
                    let scheibe = haus.scheibe(p, hin, weit + 0.4);
                    let frei = scheibe + durch - 0.01;
                    scheibe.is_finite() && haus.wand(p, hin, frei).0 >= frei
                })
                .collect()
        })
        .collect();
    bild(&offen, spalten, reihen)
}

fn bild(offen: &[Vec<bool>], spalten: usize, reihen: usize) -> Bild {
    let je_spalte: Vec<usize> = offen
        .iter()
        .map(|s| s.iter().filter(|o| **o).count())
        .collect();
    let je_reihe: Vec<usize> = (0..reihen)
        .map(|k| offen.iter().filter(|s| s[k]).count())
        .collect();
    let (Some(a), Some(b)) = (enden(&je_spalte), enden(&je_reihe)) else {
        return Bild::default();
    };
    let frei = |n: usize, laenge: usize| n as f64 >= (1.0 - SPROSSE) * laenge as f64;
    let (mut glas, mut zellen) = (0, 0);
    for i in (a.0..=a.1).filter(|&i| frei(je_spalte[i], reihen)) {
        for k in (b.0..=b.1).filter(|&k| frei(je_reihe[k], spalten)) {
            zellen += 1;
            glas += usize::from(offen[i][k]);
        }
    }
    let sprossen = |zahl: &[usize], laenge: usize| {
        let zu: Vec<bool> = zahl.iter().map(|&n| !frei(n, laenge)).collect();
        zu.windows(2).filter(|p| p[1] && !p[0]).count() + usize::from(zu[0])
    };
    Bild {
        groesse: [a, b].map(|(von, bis)| (bis - von + 1) as f64 * SCHRITT),
        sprossen: [
            sprossen(&je_spalte[a.0..=a.1], reihen),
            sprossen(&je_reihe[b.0..=b.1], spalten),
        ],
        fuellung: f64::from(glas as u32) / f64::from(zellen.max(1)),
    }
}

/// First and last row with a pane.
fn enden(zahl: &[usize]) -> Option<(usize, usize)> {
    let offen = |n: &usize| *n > 0;
    Some((zahl.iter().position(offen)?, zahl.iter().rposition(offen)?))
}

/// Is there an opening down to the floor into a room, at most `REICHWEITE` to the side?
fn tuer_daneben(haus: &Haus, w: &Fenster) -> bool {
    let hoehe = haus.boeden[w.etage] + HUEFTE;
    let schritte = (REICHWEITE / 0.25) as i32;
    (-schritte + 1..schritte).any(|i| {
        let p = plus(plus(davor(w, f64::from(i) * 0.25), w.n, 0.4), OBEN, hoehe);
        haus.raum(plus(p, w.n, -1.1), -0.2).is_some() && haus.wand(p, mal(w.n, -1.0), 1.2).0 > 1.2
    })
}

/// Point on the facade plane (height 0), `x` meters beside the window.
fn davor(w: &Fenster, x: f64) -> V3 {
    let p = w.punkt((w.lo[0] + w.hi[0]) * 0.5 + x, 0.0);
    debug_assert!((dot(p, quer(w.n)) - (w.lo[0] + w.hi[0]) * 0.5 - x).abs() < 1e-6);
    p
}
