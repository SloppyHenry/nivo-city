//! Builds the outer walls of a home as boxes: masonry around the openings, panes, frames,
//! bars, arched tops and balconies (`wandfenster.rs` says what goes where).

use super::ausblick::{HINTEN, LINKS, VORN};
use super::grundriss::{Grundriss, T};
use super::layout::{GLASS, LIFT, WALL};
use super::wandfenster::{Platz, Strecke};

/// Box roles of the window frames: light, dark, wood (`Fassadenfenster::rahmen`).
pub const RAHMEN: i64 = 8;

/// Frame and bars: width, and from where to where in the depth of the wall.
const LEISTE: f64 = 0.07;
const TIEF: [f64; 2] = [0.05, 0.15];
const GLAS: [f64; 2] = [0.09, 0.11];
/// Depth of a balcony, height and gap of its railing.
const BALKON: f64 = 1.1;
const GELAENDER: f64 = 1.05;
const STAB: f64 = 0.25;

/// Length of a wall along its axis.
pub fn laenge(g: &Grundriss, wand: usize) -> f64 {
    if wand == VORN || wand == HINTEN {
        g.breite
    } else {
        g.tiefe
    }
}

/// Box in the wall: along it, in height, and in depth from its inner face outward.
fn stein(
    g: &mut Grundriss,
    wand: usize,
    [l, r]: Strecke,
    [u, o]: Strecke,
    [q0, q1]: Strecke,
    role: i64,
) {
    let (b, t) = (g.breite, g.tiefe);
    let (min, max) = match wand {
        VORN => ([l, u, T - q1], [r, o, T - q0]),
        HINTEN => ([l, u, t - T + q0], [r, o, t - T + q1]),
        LINKS => ([T - q1, u, l], [T - q0, o, r]),
        _ => ([b - T + q0, u, l], [b - T + q1, o, r]),
    };
    g.b(min, max, role);
}

/// The wall of the current level around the holes (stretch, height).
pub fn mauer(g: &mut Grundriss, wand: usize, loecher: &[(Strecke, Strecke)]) {
    let len = laenge(g, wand);
    // The side walls stand between the front and the back wall.
    let (a, c) = if wand == VORN || wand == HINTEN {
        (0.0, len)
    } else {
        (T, len - T)
    };
    let (y0, y1) = (g.y0(), g.oben());
    let mut kanten: Vec<f64> = loecher.iter().flat_map(|l| l.0).collect();
    kanten.extend([a, c]);
    kanten.sort_by(f64::total_cmp);
    for k in kanten.windows(2).filter(|k| k[1] - k[0] > 1e-6) {
        let m = (k[0] + k[1]) * 0.5;
        let mut hier: Vec<Strecke> = loecher
            .iter()
            .filter(|l| l.0[0] < m && m < l.0[1])
            .map(|l| l.1)
            .collect();
        hier.sort_by(|a, b| a[0].total_cmp(&b[0]));
        let mut at = y0;
        for [u, o] in hier {
            stein(g, wand, [k[0], k[1]], [at, u], [0.0, T], WALL);
            at = at.max(o);
        }
        stein(g, wand, [k[0], k[1]], [at, y1], [0.0, T], WALL);
    }
}

/// Pane, frame and bars of one window; a balcony door also gets its balcony.
pub fn einbauen(g: &mut Grundriss, p: &Platz) {
    let ([l, r], [u, o]) = (p.lage, p.hoehe);
    let rolle = RAHMEN + p.rahmen as i64;
    stein(g, p.wand, p.lage, p.hoehe, GLAS, GLASS);
    for s in [[l, l + LEISTE], [r - LEISTE, r]] {
        stein(g, p.wand, s, p.hoehe, TIEF, rolle);
    }
    let innen = [l + LEISTE, r - LEISTE];
    for s in [[u, u + LEISTE], [o - LEISTE, o]] {
        stein(g, p.wand, innen, s, TIEF, rolle);
    }
    let teile = |[a, b]: Strecke, n: usize| {
        (1..=n).map(move |i| {
            let m = a + (b - a) * i as f64 / (n + 1) as f64;
            [m - LEISTE * 0.5, m + LEISTE * 0.5]
        })
    };
    for s in teile(p.lage, p.sprossen[0]) {
        stein(g, p.wand, s, [u + LEISTE, o - LEISTE], TIEF, rolle);
    }
    for s in teile(p.hoehe, p.sprossen[1]) {
        stein(g, p.wand, innen, s, TIEF, rolle);
    }
    if p.bogen {
        bogen(g, p);
    }
    if p.tuer {
        balkon(g, p);
    }
}

/// Fills the upper corners in three steps.
fn bogen(g: &mut Grundriss, p: &Platz) {
    let ([l, r], [u, o]) = (p.lage, p.hoehe);
    let hoch = ((r - l) * 0.5).min((o - u) * 0.35) / 3.0;
    for i in 0..3 {
        let anteil = (2.5 - f64::from(i)) / 3.0;
        let ein = (r - l) * 0.5 * (1.0 - (1.0 - anteil * anteil).sqrt());
        let y = [o - hoch * f64::from(i + 1), o - hoch * f64::from(i)];
        stein(g, p.wand, [l, l + ein], y, [0.0, T], WALL);
        stein(g, p.wand, [r - ein, r], y, [0.0, T], WALL);
    }
}

/// Handle of the balcony door and what one sees through it: a slab with a railing.
fn balkon(g: &mut Grundriss, p: &Platz) {
    let ([l, r], u) = (p.lage, p.hoehe[0]);
    let griff = [r - LEISTE - 0.12, r - LEISTE - 0.08];
    stein(g, p.wand, griff, [u + 0.95, u + 1.15], [0.0, TIEF[0]], LIFT);
    let (a, c) = (l - 0.4, r + 0.4);
    let (vorn, hinten) = (T + BALKON, T);
    stein(g, p.wand, [a, c], [u - 0.2, u - 0.02], [hinten, vorn], LIFT);
    let (y, oben) = ([u, u + GELAENDER], [u + GELAENDER, u + GELAENDER + 0.05]);
    stein(g, p.wand, [a, c], oben, [vorn - 0.05, vorn], LIFT);
    for s in [[a, a + 0.05], [c - 0.05, c]] {
        stein(g, p.wand, s, oben, [hinten, vorn - 0.05], LIFT);
        let n = (BALKON / STAB) as i32;
        for i in 0..n {
            let q = hinten + STAB * f64::from(i) + 0.1;
            stein(g, p.wand, s, y, [q, q + 0.03], LIFT);
        }
    }
    let n = ((c - a) / STAB).round() as i32;
    for i in 0..=n {
        let x = (a + (c - a) * f64::from(i) / f64::from(n)).min(c - 0.03);
        stein(
            g,
            p.wand,
            [x, x + 0.03],
            y,
            [vorn - 0.04, vorn - 0.01],
            LIFT,
        );
    }
}
