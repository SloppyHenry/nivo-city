//! Old and new rooms of a room model for `umbau.rs`, in room coordinates (origin in the
//! middle of the floor).

use super::wohnung_raum;
use crate::interior::grundriss::{Grundriss, T};

/// One room before and after, as rectangles `[x0, z0, x1, z1]`.
#[derive(Clone, Debug, PartialEq)]
pub struct Raum {
    pub alt: [f64; 4],
    pub neu: [f64; 4],
    /// Where the old room may be cut to stretch it, per axis (x, z).
    pub linien: [[f64; 2]; 2],
}

impl Raum {
    /// Distance of an old point to the old rectangle; 0 or less inside.
    pub fn abstand(&self, x: f64, z: f64) -> f64 {
        let [x0, z0, x1, z1] = self.alt;
        (x0 - x).max(x - x1).max(z0 - z).max(z - z1)
    }
}

struct Heim {
    typ: &'static str,
    breite: f64,
    tiefe: f64,
    /// Behind the entrance and beside the authored inner walls and columns.
    linien: [[f64; 2]; 2],
}

/// The authored homes before December 2026.
const ALTE_HEIME: &[Heim] = &[
    Heim {
        typ: "innen/wohnen/wg_zimmer",
        breite: 4.0,
        tiefe: 4.0,
        linien: [[-2.0, 0.25], [-0.7, 2.0]],
    },
    Heim {
        typ: "innen/wohnen/einzimmer",
        breite: 5.0,
        tiefe: 7.0,
        linien: [[-0.75, 0.35], [-2.2, 1.35]],
    },
    Heim {
        typ: "innen/wohnen/loft",
        breite: 8.0,
        tiefe: 10.0,
        linien: [[-0.9, 0.9], [-3.7, -0.3]],
    },
    Heim {
        typ: "innen/wohnen/penthouse",
        breite: 10.0,
        tiefe: 15.0,
        linien: [[-0.8, 1.8], [-6.2, -0.7]],
    },
];

/// Rooms of model `typ`, old and new; empty for an unknown model.
pub fn raeume(typ: &str) -> Vec<Raum> {
    if let (Some(alt), Some(neu)) = (wohnung_raum::plan_alt(typ), wohnung_raum::plan(typ)) {
        return wohnung(&alt, &neu);
    }
    let heim = ALTE_HEIME.iter().find(|h| h.typ == typ);
    heim.map(|h| {
        let r = super::moebel_katalog::raum(typ);
        Raum {
            alt: mittig(h.breite, h.tiefe),
            neu: mittig(r.breite, r.tiefe),
            linien: h.linien,
        }
    })
    .into_iter()
    .collect()
}

fn mittig(b: f64, t: f64) -> [f64; 4] {
    [-b * 0.5, -t * 0.5, b * 0.5, t * 0.5]
}

/// Old home model that holds pieces up to `hx`, `hz` from the middle; `typ` if it does.
pub fn heim_fuer(typ: &str, hx: f64, hz: f64) -> Option<&'static str> {
    let passt = |h: &&Heim| hx <= h.breite * 0.5 && hz <= h.tiefe * 0.5;
    let eigen = ALTE_HEIME.iter().filter(passt).find(|h| h.typ == typ);
    eigen
        .or_else(|| ALTE_HEIME.iter().find(passt))
        .map(|h| h.typ)
}

/// The rooms of a flat pair up by kind and order. One without a partner stretches with the
/// flat as a whole.
fn wohnung(alt: &Grundriss, neu: &Grundriss) -> Vec<Raum> {
    let mut out = Vec::new();
    for (i, a) in alt.raeume.iter().enumerate() {
        let art = |g: &Grundriss, k: usize| (gruppe(g.raeume[k].name), g.raeume[k].ebene);
        let nr = (0..i).filter(|&k| art(alt, k) == art(alt, i)).count();
        let partner = (0..neu.raeume.len())
            .filter(|&k| art(neu, k) == art(alt, i))
            .nth(nr);
        // Only the ground floor can be furnished.
        if let (Some(k), 0) = (partner, a.ebene) {
            let (alt, neu) = (in_raum(alt, a.rect), in_raum(neu, neu.raeume[k].rect));
            out.push(Raum {
                alt,
                neu,
                linien: [[alt[0], alt[2]], [alt[1], alt[3]]],
            });
        }
    }
    if out.is_empty() {
        let (a, n) = (
            mittig(alt.breite - 2.0 * T, alt.tiefe - 2.0 * T),
            mittig(neu.breite - 2.0 * T, neu.tiefe - 2.0 * T),
        );
        out.push(Raum {
            alt: a,
            neu: n,
            linien: [[a[0], a[2]], [a[1], a[3]]],
        });
    }
    out
}

/// Bedrooms and studies are the same row of rooms at the windows; the name follows the width.
fn gruppe(name: &str) -> &str {
    match name {
        "Arbeiten" => "Schlafen",
        n => n,
    }
}

fn in_raum(g: &Grundriss, r: [f64; 4]) -> [f64; 4] {
    let (mx, mz) = (g.breite * 0.5, g.tiefe * 0.5);
    [r[0] - mx, r[1] - mz, r[2] - mx, r[3] - mz]
}
