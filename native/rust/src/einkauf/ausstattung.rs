//! Furnishes the rooms of a shop for the business chosen on the map, with furniture models the
//! game has: which ones a business takes says `ausstattung.json`, their outline, compartments
//! and seats `stuecke.json` (`tools/dev/shop_rooms.py`). The till stands first, then what
//! belongs to it, then walls, corners and the middle; doors and ways stay free (`stellplan.rs`).

use super::Raum;
use super::auslage::gedreht;
use super::moebelliste::{Liste, STUECKE, Stueck};
use super::plan::{Fach, Kasse, Ort, Plan, Punkt};
use super::regale::GANG;
use super::sitzgruppen::{hocker, spiegelplaetze, tische};
use super::stellplan::Laden;
use super::warenplaetze::fuellen;
use crate::leben::geschaeft::Art;

/// Floor for the staff behind a till that does not bring its own (m).
const HINTEN: f64 = 0.62;
/// Free floor in front of tables and things to look at (m).
const DAVOR: f64 = 0.6;
/// One lamp lights this much of a room (m); the ceiling is this high above the floor (m).
const LAMPE_JE: f64 = 3.0;
const DECKE: f64 = 2.5;
/// Furniture lower than this leaves the wall above it free for a picture (m).
const NIEDRIG: f64 = 1.15;

/// The rooms of a shop, furnished; `art`: what it sells, `None` for a business without goods.
pub(super) fn einrichten(raum: &Raum, liste: &Liste, art: Option<&Art>) -> Plan {
    let id = art.map_or("", |a| a.id.as_str());
    let gaeste = liste.hocker.is_some() || !liste.tische.is_empty();
    let mut plan: Option<Plan> = None;
    for raum in raum.einzeln() {
        let mut l = Laden::neu(&raum, id);
        // Guests are served at one counter, goods are paid where they are.
        if plan.is_none() || !gaeste {
            theke(&mut l, liste);
        }
        moebel(&mut l, liste);
        if let Some(art) = art {
            ausstellen(&mut l, art);
        }
        bilder(&mut l, liste);
        lampen(&mut l, &liste.licht);
        match &mut plan {
            None => plan = Some(l.plan),
            Some(p) => dazu(p, l.plan),
        }
    }
    let mut plan = plan.expect("a shop has at least one room");
    if let Some(art) = art {
        fuellen(&mut plan.faecher, art);
    }
    plan
}

/// Big devices and furniture that are delivered stand between the shelves.
fn ausstellen(l: &mut Laden, art: &Art) {
    let gross: Vec<_> = (art.sortiment.iter())
        .filter(|w| w.art == "moebel")
        .collect();
    l.ausstellen(&gross);
}

/// The next room of the same shop.
fn dazu(plan: &mut Plan, mehr: Plan) {
    plan.weitere.push(mehr.raum);
    plan.orte.extend(mehr.orte);
    plan.sitze.extend(mehr.sitze);
    plan.faecher.extend(mehr.faecher);
    plan.kassen.extend(mehr.kassen);
}

/// Puts `teil` down with the middle of its outline at (x, z).
pub(super) fn hinstellen(
    l: &mut Laden,
    teil: &str,
    s: &Stueck,
    x: f64,
    z: f64,
    grad: f64,
    bedient: bool,
) {
    let mitte = [(s.rand[0] + s.rand[2]) * 0.5, (s.rand[1] + s.rand[3]) * 0.5];
    let (ox, oz) = gedreht(x, z, grad, -mitte[0], -mitte[1]);
    let boden = l.raum.boden;
    l.plan.orte.push(Ort {
        teil: teil.into(),
        x: ox,
        y: boden,
        z: oz,
        grad,
    });
    for p in &s.platz {
        let (px, pz) = gedreht(ox, oz, grad, p.x, p.z);
        l.plan.faecher.push(Fach {
            x: px,
            y: boden + p.y,
            z: pz,
            grad: grad + p.grad,
            breite: p.breite,
            tiefe: p.tiefe,
            hoehe: p.hoehe,
            art: p.art.clone(),
            neig: p.neig,
            // For now the group of goods the shelf is made for ([`fuellen`]).
            ware: p.gruppe.clone(),
            bedient,
            platz: 0,
        });
    }
    for q in &s.sitz {
        let (sx, sz) = gedreht(ox, oz, grad, q[0], q[2]);
        let blick = (grad + q[3]).rem_euclid(360.0);
        l.plan.sitze.push([sx, boden + q[1], sz, blick]);
    }
}

/// The counter with its till, as near to the door as it fits, and the stools before it.
fn theke(l: &mut Laden, liste: &Liste) {
    let Some(s) = STUECKE.get(&liste.theke) else {
        return;
    };
    let hinten = if liste.hocker.is_some() { 0.0 } else { HINTEN };
    let vorn = if liste.hocker.is_some() { 1.5 } else { GANG };
    let (b, t) = (s.breite(), s.tiefe() + hinten);
    let mut orte = l.wandplaetze_fein(b, t);
    let tuer = l.raum.tuer;
    let weit = |o: &[f64; 3]| (o[0] - tuer[0]).hypot(o[1] - tuer[1]);
    orte.sort_by(|a, b| weit(a).total_cmp(&weit(b)));
    for [x, z, grad] in orte {
        if !l.frei(x, z, grad, b, t, vorn) {
            continue;
        }
        // The outline ends at the wall, the counter stands before the staff.
        let (mx, mz) = gedreht(x, z, grad, 0.0, -hinten * 0.5);
        hinstellen(l, &liste.theke, s, mx, mz, grad, true);
        l.merke_hoehe([x, z, grad], b, t, s.hoehe);
        kasse(l, s, grad);
        if let Some(h) = &liste.hocker {
            hocker(l, h, s, (x, z, grad));
        }
        return;
    }
}

/// The till of the counter that was put down last.
fn kasse(l: &mut Laden, s: &Stueck, grad: f64) {
    let Some(o) = l.plan.orte.last() else { return };
    let (x, z) = (o.x, o.z);
    let punkt = |p: &Punkt| {
        let (px, pz) = gedreht(x, z, grad, p[0], p[1]);
        [px, pz, (grad + p[2]).rem_euclid(360.0)]
    };
    let vorn = [0.0, s.rand[1] - 0.45, 180.0];
    l.plan.kassen.push(Kasse {
        art: "theke".into(),
        x,
        z,
        grad,
        kunde: punkt(s.kunde.as_ref().unwrap_or(&vorn)),
        personal: s.personal.as_ref().map(punkt),
    });
}

/// Everything else on the floor.
fn moebel(l: &mut Laden, liste: &Liste) {
    if let Some(s) = &liste.spiegel {
        spiegelplaetze(l, s);
    }
    for (teil, n) in &liste.ecke {
        an_die_wand(l, teil, *n, DAVOR);
    }
    for (teil, n) in &liste.nische {
        an_die_wand(l, teil, *n, DAVOR);
    }
    for (teil, n) in &liste.wand {
        an_die_wand(l, teil, *n, GANG);
    }
    for (teil, n) in &liste.mitte {
        frei_im_raum(l, teil, *n);
    }
    for g in &liste.tische {
        tische(l, g);
    }
}

fn an_die_wand(l: &mut Laden, teil: &str, n: usize, davor: f64) {
    let Some(s) = STUECKE.get(teil) else { return };
    // The board needs the way of the dart.
    let davor = if s.tiefe() < 0.2 { 2.2 } else { davor };
    let (b, t) = (s.breite(), s.tiefe());
    let mut da = 0;
    for [x, z, grad] in l.wandplaetze_fein(b, t) {
        if da < n && l.frei(x, z, grad, b, t, davor) {
            hinstellen(l, teil, s, x, z, grad, false);
            l.merke_hoehe([x, z, grad], b, t, s.hoehe);
            da += 1;
        }
    }
}

/// Up to `n` pieces in pairs back to back down the middle of the room; low ones stand alone where
/// a pair is too wide.
fn frei_im_raum(l: &mut Laden, teil: &str, n: usize) {
    let Some(s) = STUECKE.get(teil) else { return };
    if reihe(l, teil, s, n, true) == 0 && s.hoehe < NIEDRIG {
        reihe(l, teil, s, n, false);
    }
}

fn reihe(l: &mut Laden, teil: &str, s: &Stueck, n: usize, paar: bool) -> usize {
    let [x0, z0, x1, z1] = l.raum.raum;
    let (b, t) = (s.breite(), s.tiefe());
    let mx = (x0 + x1) * 0.5;
    let mut da = 0;
    let mut z = z1 - GANG - b * 0.5;
    while z - b * 0.5 > z0 + GANG && da < n {
        if !paar {
            if l.frei_beidseits([mx, z, 90.0], b, t, GANG * 0.8) {
                hinstellen(l, teil, s, mx, z, 90.0, false);
                da += 1;
            }
        } else if l.frei_beidseits([mx, z, 90.0], b, 2.0 * t, GANG * 0.8) {
            // One box for both, so none of them is left alone.
            hinstellen(l, teil, s, mx - t * 0.5, z, 90.0, false);
            hinstellen(l, teil, s, mx + t * 0.5, z, 270.0, false);
            da += 2;
        }
        z -= b + 0.02;
    }
    da
}

/// Pictures in turns where no high furniture hides the wall.
fn bilder(l: &mut Laden, liste: &Liste) {
    let frei = l.wandflaechen(NIEDRIG);
    for (nr, [x, z, grad]) in frei.into_iter().enumerate() {
        let Some((teil, hoch)) = liste.bild.get(nr % liste.bild.len().max(1)) else {
            return;
        };
        let boden = l.raum.boden;
        l.plan.orte.push(Ort {
            teil: teil.clone(),
            x,
            y: boden + hoch,
            z,
            grad,
        });
    }
}

/// Lamps in a grid below the ceiling.
fn lampen(l: &mut Laden, teil: &str) {
    let [x0, z0, x1, z1] = l.raum.raum;
    // Pendants stand on the point they hang down to.
    let haengt = STUECKE
        .get(teil)
        .map_or(0.0, |s| if s.unten < -0.02 { 0.0 } else { s.hoehe });
    let n = |lang: f64| (lang / LAMPE_JE).round().max(1.0) as usize;
    let (nx, nz) = (n(x1 - x0), n(z1 - z0));
    for i in 0..nx {
        for k in 0..nz {
            l.plan.orte.push(Ort {
                teil: teil.into(),
                x: x0 + (x1 - x0) * (i as f64 + 0.5) / nx as f64,
                y: l.raum.boden + DECKE - haengt,
                z: z0 + (z1 - z0) * (k as f64 + 0.5) / nz as f64,
                grad: 0.0,
            });
        }
    }
}

#[cfg(test)]
#[path = "ausstattung_tests.rs"]
mod tests;
