//! Where people sit in a shop room: stools at the counter, tables with chairs, chairs in front
//! of mirrors.

use super::auslage::gedreht;
use super::ausstattung::hinstellen;
use super::moebelliste::{Gruppe, STUECKE, Spiegel, Stueck};
use super::regale::GANG;
use super::stellplan::Laden;

/// Between two stools at a counter, and from its front to their middle (m).
const HOCKER_ABSTAND: f64 = 0.75;
const HOCKER_VORN: f64 = 0.32;

/// From the edge of a table to the middle of a chair (m).
const STUHL_VORN: f64 = 0.24;
/// From the wall behind a mirror to the middle of the chair, and the width of one place (m).
const STUHL_WEG: f64 = 1.25;
const PLATZ_B: f64 = 1.1;

/// Stools along the counter with its middle at `at`; the till stays free.
pub(super) fn hocker(l: &mut Laden, teil: &str, theke: &Stueck, at: (f64, f64, f64)) {
    let Some(s) = STUECKE.get(teil) else { return };
    let (x, z, grad) = at;
    let kunde = l.plan.kassen.last().map_or([x, z, 0.0], |k| k.kunde);
    let n = ((theke.breite() - 0.4) / HOCKER_ABSTAND).floor() as usize;
    for i in 0..n {
        let seite = (i as f64 - (n as f64 - 1.0) * 0.5) * HOCKER_ABSTAND;
        let vor = -theke.tiefe() * 0.5 - HOCKER_VORN;
        let (hx, hz) = gedreht(x, z, grad, seite, vor);
        if (hx - kunde[0]).hypot(hz - kunde[1]) > HOCKER_ABSTAND * 0.9 {
            hinstellen(l, teil, s, hx, hz, (grad + 180.0).rem_euclid(360.0), false);
        }
    }
}

/// Tables with their chairs, wherever one still gets past.
pub(super) fn tische(l: &mut Laden, g: &Gruppe) {
    let (Some(tisch), Some(stuhl)) = (STUECKE.get(&g.tisch), STUECKE.get(&g.stuhl)) else {
        return;
    };
    let [x0, z0, x1, z1] = l.raum.raum;
    let weg = tisch.tiefe() * 0.5 + STUHL_VORN;
    let lang = 2.0 * (weg + stuhl.tiefe() * 0.5);
    let quer = if g.plaetze > 2 { lang } else { tisch.breite() };
    let mut da = 0;
    let mut z = z1 - lang * 0.5 - 0.05;
    while z - lang * 0.5 > z0 {
        let mut x = x0 + quer * 0.5 + 0.05;
        while x + quer * 0.5 < x1 && da < g.zahl {
            if l.frei_beidseits([x, z, 90.0], lang, quer, 0.45) {
                hinstellen(l, &g.tisch, tisch, x, z, 0.0, false);
                for grad in [180.0, 0.0, 90.0, 270.0].iter().take(g.plaetze) {
                    // The chair faces the table.
                    let (sx, sz) = gedreht(x, z, *grad, 0.0, weg);
                    hinstellen(l, &g.stuhl, stuhl, sx, sz, *grad, false);
                }
                da += 1;
            }
            x += 0.25;
        }
        z -= 0.25;
    }
}

/// Mirrors at the wall with a chair that looks into each.
pub(super) fn spiegelplaetze(l: &mut Laden, p: &Spiegel) {
    let (Some(stuhl), Some(spiegel)) = (STUECKE.get(&p.stuhl), STUECKE.get(&p.spiegel)) else {
        return;
    };
    let tief = STUHL_WEG + stuhl.tiefe() * 0.5;
    let mut da = 0;
    for [x, z, grad] in l.wandplaetze_fein(PLATZ_B, tief) {
        if da < p.zahl && l.frei(x, z, grad, PLATZ_B, tief, GANG * 0.7) {
            // Both are placed from the wall behind the box.
            let wand = |weg: f64| gedreht(x, z, grad, 0.0, tief * 0.5 - weg);
            let (sx, sz) = wand(spiegel.tiefe() * 0.5);
            hinstellen(l, &p.spiegel, spiegel, sx, sz, grad, false);
            let (cx, cz) = wand(STUHL_WEG);
            hinstellen(
                l,
                &p.stuhl,
                stuhl,
                cx,
                cz,
                (grad + 180.0).rem_euclid(360.0),
                false,
            );
            l.merke_hoehe([x, z, grad], PLATZ_B, tief, spiegel.hoehe);
            da += 1;
        }
    }
}
