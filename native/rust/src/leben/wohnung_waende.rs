//! Fixed inner walls of the authored homes (`moebel_katalog::RAEUME`). Their models bring them
//! along, so the rules know them as numbers; `tests/unit/test_home_walls.gd` compares both.
//! Doorways stay open. What stood in a wall before the rule stays there until it is moved.

use super::einrichtung::{self as e, WohnungStand};
use super::moebel_katalog as kat;
use super::wohnung_raum::{self, Sperren};

type Rechteck = [f64; 4];

struct Heim {
    typ: &'static str,
    /// From the floor up into the space of furniture, `[x0, z0, x1, z1]` in room coordinates.
    boden: &'static [Rechteck],
    /// Up to the ceiling, lintels included.
    decke: &'static [Rechteck],
}

const HEIME: &[Heim] = &[
    // Bathroom in the back corner.
    Heim {
        typ: "innen/wohnen/einzimmer",
        boden: &[
            [1.4, 2.4, 1.5, 4.5],
            [1.5, 2.4, 1.8, 2.5],
            [3.2, 2.4, 3.5, 2.5],
        ],
        decke: &[[1.4, 2.4, 1.5, 4.5], [1.4, 2.4, 3.5, 2.5]],
    },
    // Two steel columns with their feet, two room dividers below the ceiling.
    Heim {
        typ: "innen/wohnen/loft",
        boden: &[
            [-3.625, 1.3, -3.375, 1.55],
            [3.375, 1.3, 3.625, 1.55],
            [-5.5, 2.4, -2.5, 2.5],
            [2.5, 2.4, 5.5, 2.5],
        ],
        decke: &[[-3.575, 1.35, -3.425, 1.5], [3.425, 1.35, 3.575, 1.5]],
    },
    // Bedroom, bathroom and the glass front to the roof terrace.
    Heim {
        typ: "innen/wohnen/penthouse",
        boden: &[
            [-2.5, 0.9, -2.4, 1.25],
            [-2.5, 2.65, -2.4, 6.0],
            [-6.5, 0.9, -2.4, 1.0],
            [3.4, 2.9, 3.5, 6.0],
            [3.4, 2.9, 4.0, 3.0],
            [5.4, 2.9, 6.5, 3.0],
            [-6.5, 6.0, 6.5, 6.1],
        ],
        decke: &[
            [-2.5, 0.9, -2.4, 6.0],
            [-6.5, 0.9, -2.4, 1.0],
            [3.4, 2.9, 3.5, 6.0],
            [3.4, 2.9, 6.5, 3.0],
        ],
    },
];

/// Fixed inner walls of authored home `typ` (none for other models).
pub fn feste(typ: &str) -> Sperren {
    let heim = HEIME.iter().find(|h| h.typ == typ);
    heim.map_or_else(Sperren::default, |h| Sperren {
        boden: h.boden.to_vec(),
        decke: h.decke.to_vec(),
    })
}

/// What is in the way in the home `stand`: gaps broken into the fixed walls are free.
pub fn sperren(stand: &WohnungStand) -> Sperren {
    let mut s = wohnung_raum::sperren(&stand.typ);
    if !wohnung_raum::ist_wohnung(&stand.typ) {
        for a in &stand.abriss {
            let loch = [a.x0, a.z0, a.x1, a.z1];
            s.boden = ohne(&s.boden, loch);
            s.decke = ohne(&s.decke, loch);
        }
    }
    s
}

/// `rects` without the part inside `loch`.
fn ohne(rects: &[Rechteck], loch: Rechteck) -> Vec<Rechteck> {
    let mut out = Vec::new();
    for &[x0, z0, x1, z1] in rects {
        let (a, b) = (loch[0].clamp(x0, x1), loch[2].clamp(x0, x1));
        let (c, d) = (loch[1].clamp(z0, z1), loch[3].clamp(z0, z1));
        if a >= b || c >= d {
            out.push([x0, z0, x1, z1]);
            continue;
        }
        let teile = [
            [x0, z0, a, z1],
            [b, z0, x1, z1],
            [a, z0, b, c],
            [a, d, b, z1],
        ];
        out.extend(teile.into_iter().filter(|r| r[2] > r[0] && r[3] > r[1]));
    }
    out
}

/// Whether the change from `vorher` puts a piece into a wall. Pieces that stay where they were
/// do not count.
pub fn neu_in_wand(vorher: &WohnungStand, stand: &WohnungStand) -> bool {
    let sperren = sperren(stand);
    let steht = |m: &e::Stueck| {
        let ort = |s: &e::Stueck| (s.x, s.z, s.rot, s.auf.clone());
        let alt = vorher.moebel.iter().find(|a| a.uid == m.uid);
        alt.is_some_and(|a| ort(a) == ort(m))
    };
    stand
        .moebel
        .iter()
        .any(|m| e::in_wand(&sperren, m) && !steht(m))
}

/// Whether `typ` is an authored home; its stored furnishing is never cleared out of the walls.
pub fn ist_heim(typ: &str) -> bool {
    kat::RAEUME.iter().any(|r| r.typ == typ)
}

#[cfg(test)]
#[path = "wohnung_waende_tests.rs"]
mod tests;
