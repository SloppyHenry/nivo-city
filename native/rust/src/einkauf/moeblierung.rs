//! Furnishes an empty sales room for a kind of shop. The way in stays free, every piece has
//! room to stand in front of it, and every ware of the shop gets a compartment if the room is
//! large enough. The same room and kind always give the same plan.

use super::Raum;
use super::auslage::gedreht;
use super::masse;
use super::plan::{Fach, Plan};
use super::regale::{AUSLAGE, Bau, INSELREGAL, KUEHLREGAL, STANGE, TISCH, WANDREGAL};
use super::stellplan::Laden;
use crate::leben::geschaeft::{Art, Ware};
use crate::leben::moebel_angebot;

/// Rooms from here on get checkout belts and self-service tills.
const GROSS: f64 = 14.0;

/// More goods per m² of sales area than this do not all fit on the shelves.
const WAREN_JE_M2: f64 = 3.0;

/// Which shelf the group of goods stands on.
fn bau_fuer(gruppe: &str) -> Bau {
    match gruppe {
        "obst" | "gemuese" => AUSLAGE,
        "kuehl" | "fleisch" | "kaese" => KUEHLREGAL,
        _ => WANDREGAL,
    }
}

/// Gives `faecher` the goods `waren` in order: neighbours get the same ware when there are
/// more compartments than goods.
fn verteilen(faecher: &mut [&mut Fach], waren: &[&Ware]) {
    let (n, k) = (faecher.len(), waren.len());
    if k == 0 {
        return;
    }
    for (i, f) in faecher.iter_mut().enumerate() {
        let w = if n >= k { i * k / n } else { i };
        f.ware.clone_from(&waren[w].id);
    }
}

/// Furnishes `raum` for the kind `art`.
pub fn einrichten(raum: &Raum, art: &Art) -> Plan {
    let mut l = Laden::neu(raum, &art.id);
    let [x0, z0, x1, z1] = raum.raum;
    let gross = x1 - x0 >= GROSS && z1 - z0 >= 8.0;
    let moebelwaren: Vec<&Ware> = art.sortiment.iter().filter(|w| w.art == "moebel").collect();
    match art.form.as_str() {
        "theke" => l.bedientheke(),
        _ if gross && art.koerbe == "wagen" => l.kassenzone(),
        _ => l.kassentheke(),
    }
    l.koerbe(art);
    match art.form.as_str() {
        "kleidung" => kleidung(&mut l, art),
        "elektro" => {
            let klein: Vec<&Ware> = art.sortiment.iter().filter(|w| w.art != "moebel").collect();
            l.ausstellen(&moebelwaren);
            let tische = klein.len().div_ceil(TISCH.je_boden);
            l.inseln(&TISCH, tische);
            let da = l.plan.faecher.iter().filter(|f| f.ware.is_empty()).count();
            if da < klein.len() {
                l.an_die_wand(&WANDREGAL, 1);
            }
            fuellen(&mut l, &klein);
        }
        "ausstellung" => l.ausstellen(&ausstellung(&moebelwaren)),
        _ => {
            l.ausstellen(&moebelwaren);
            regalladen(&mut l, art);
        }
    }
    l.plan.faecher.retain(|f| !f.ware.is_empty());
    l.plan
}

/// Clothes hang on rails, shoes, hats and small things lie on a shelf.
fn kleidung(l: &mut Laden, art: &Art) {
    let [x0, z0, x1, z1] = l.raum.raum;
    l.umkleiden(match (x1 - x0) * (z1 - z0) {
        ..14.0 => 0,
        ..25.0 => 1,
        _ => 2,
    });
    let liegt = |w: &&Ware| {
        let slot = w.teil.as_ref().map_or("", |t| t.0.as_str());
        ["schuhe", "kopfbedeckung", "accessoire"].contains(&slot)
    };
    let (klein, haengt): (Vec<&Ware>, Vec<&Ware>) = art.sortiment.iter().partition(liegt);
    if !klein.is_empty() {
        let je = WANDREGAL.je_boden * WANDREGAL.boeden.len();
        l.an_die_wand(&WANDREGAL, klein.len().div_ceil(je));
        fuellen(l, &klein);
    }
    if haengt.is_empty() {
        return;
    }
    let braucht = haengt.len().div_ceil(STANGE.je_boden);
    let da = l.an_die_wand(&STANGE, braucht.max(6));
    l.inseln(&STANGE, (braucht + 4).saturating_sub(da));
    fuellen(l, &haengt);
}

/// Shelves by product group, first along the walls, then in the middle.
fn regalladen(l: &mut Laden, art: &Art) {
    let waren: Vec<&Ware> = art.sortiment.iter().filter(|w| w.art != "moebel").collect();
    if art.form == "theke" {
        let da = l.plan.faecher.iter().filter(|f| f.ware.is_empty()).count();
        if da < waren.len() {
            l.an_die_wand(&WANDREGAL, (waren.len() - da).div_ceil(8));
        }
        return fuellen(l, &waren);
    }
    let mut gruppen: Vec<(&str, Vec<&Ware>)> = Vec::new();
    for w in &waren {
        match gruppen.iter_mut().find(|g| g.0 == w.gruppe) {
            Some(g) => g.1.push(w),
            None => gruppen.push((&w.gruppe, vec![w])),
        }
    }
    // The special shelves take their goods only; everything else shares the rest. Where the range
    // is too big for the room, one of each leaves the walls to the other groups.
    let [x0, z0, x1, z1] = l.raum.raum;
    let eng = waren.len() as f64 > WAREN_JE_M2 * (x1 - x0) * (z1 - z0);
    let mut rest: Vec<&Ware> = Vec::new();
    for (gruppe, waren) in gruppen {
        let bau = bau_fuer(gruppe);
        let je = bau.je_boden * bau.boeden.len();
        let ziel = if eng { 1 } else { waren.len().div_ceil(je) };
        if bau.form == WANDREGAL.form || l.an_die_wand(&bau, ziel) == 0 {
            rest.extend(waren);
            continue;
        }
        let leer = l.plan.faecher.iter().filter(|f| f.ware.is_empty()).count();
        let passt = waren.len().min(leer);
        fuellen(l, &waren[..passt]);
        rest.extend(&waren[passt..]);
    }
    l.an_die_wand(&WANDREGAL, usize::MAX);
    l.inseln(&INSELREGAL, usize::MAX);
    fuellen(l, &rest);
}

/// Fills all compartments that are still empty; too few are split in two.
fn fuellen(l: &mut Laden, waren: &[&Ware]) {
    let mut leer: Vec<Fach> = Vec::new();
    l.plan.faecher.retain(|f| {
        let ist_leer = f.ware.is_empty();
        if ist_leer {
            leer.push(f.clone());
        }
        !ist_leer
    });
    while leer.len() < waren.len() && leer.iter().any(|f| f.breite > 0.4) {
        leer = leer.into_iter().flat_map(halbiert).collect();
    }
    let waren = auswahl(waren, leer.len());
    verteilen(&mut leer.iter_mut().collect::<Vec<_>>(), &waren);
    // A ware wider than its compartment would reach into the next one.
    for f in &mut leer {
        f.breite = f.breite.max(masse(&f.ware).b);
    }
    l.plan.faecher.append(&mut leer);
}

/// What a small shop carries of its range: `platz` goods, in turn one of every group, in the
/// order of the range.
fn auswahl<'a>(waren: &[&'a Ware], platz: usize) -> Vec<&'a Ware> {
    if waren.len() <= platz {
        return waren.to_vec();
    }
    // The how manieth of its group every ware is.
    let reihe = |i: usize| {
        let gruppe = &waren[i].gruppe;
        waren[..i].iter().filter(|w| &w.gruppe == gruppe).count()
    };
    let mut nummern: Vec<usize> = (0..waren.len()).collect();
    nummern.sort_by_key(|&i| reihe(i));
    nummern.truncate(platz);
    nummern.sort_unstable();
    nummern.into_iter().map(|i| waren[i]).collect()
}

fn halbiert(f: Fach) -> Vec<Fach> {
    let halb = f.breite * 0.5;
    [-0.5, 0.5]
        .map(|s| {
            let (x, z) = gedreht(f.x, f.z, f.grad, s * halb, 0.0);
            Fach {
                x,
                z,
                breite: halb - 0.02,
                ..f.clone()
            }
        })
        .to_vec()
}

/// What the furniture store shows first: pieces only it sells, then the others mixed.
fn ausstellung<'a>(waren: &[&'a Ware]) -> Vec<&'a Ware> {
    let nur_hier = |w: &&&Ware| {
        moebel_angebot::angebot(&w.id).is_some_and(|a| a.weg == moebel_angebot::GESCHAEFT)
    };
    let mut out: Vec<&Ware> = waren.iter().filter(nur_hier).copied().collect();
    let rest: Vec<&Ware> = waren.iter().filter(|w| !nur_hier(w)).copied().collect();
    // Step through the alphabet, so not only lamps stand there.
    for start in 0..7 {
        out.extend(rest.iter().skip(start).step_by(7));
    }
    out
}
