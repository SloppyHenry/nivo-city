//! Which way pieces look (`rot` 0 = -z, counted anticlockwise from above; the back rest is
//! behind) and what follows from it: a chair may be pushed under the table it looks at, and the
//! chair and the toilet of old starter homes, placed the wrong way round, are turned.

use super::einrichtung::{Stueck, Wohnungen, half_size};
use super::moebel_katalog::MoebelDef;

/// A chair goes at most this share of its depth under a table: the back rest stays outside.
const DARUNTER: f64 = 0.5;
/// Lowest top a pair of knees fits under (m).
const KNIEHOCH: f64 = 0.65;
const EPS: f64 = 0.01;

/// Direction (x, z) the front of a piece turned by `rot` quarter turns looks to.
pub fn vorn(rot: i64) -> (f64, f64) {
    match rot.rem_euclid(4) {
        0 => (0.0, -1.0),
        1 => (-1.0, 0.0),
        2 => (0.0, 1.0),
        _ => (1.0, 0.0),
    }
}

/// A chair with a back rest that belongs at a table.
pub fn ist_stuhl(teil: &str) -> bool {
    teil.starts_with("stuhl_") || teil.starts_with("buerostuhl_") || teil == "gaming_stuhl_neon"
}

/// A table people sit at.
pub fn ist_tisch(def: &MoebelDef) -> bool {
    let id = def.id.as_str();
    let platte = id.contains("tisch") || matches!(id, "schulbank_zweier" | "lehrerpult");
    let anderes = ["lampe", "holo_", "stehtisch"]
        .iter()
        .any(|w| id.contains(w));
    platte && !anderes && def.hoehe >= KNIEHOCH && def.montage == "boden"
}

/// Whether two overlapping pieces are a chair pushed under its table.
pub fn untergeschoben(a: (&Stueck, &MoebelDef), b: (&Stueck, &MoebelDef)) -> bool {
    let (stuhl, tisch) = if ist_stuhl(&a.0.teil) { (a, b) } else { (b, a) };
    if !ist_stuhl(&stuhl.0.teil) || !ist_tisch(tisch.1) {
        return false;
    }
    let (vx, vz) = vorn(stuhl.0.rot);
    // A desk has its legroom in front only.
    let (tx, tz) = vorn(tisch.0.rot);
    if (tisch.0.teil.starts_with("schreibtisch_") || !tisch.0.teil.contains("tisch"))
        && vx * tx + vz * tz > -0.5
    {
        return false;
    }
    let (dx, dz) = (tisch.0.x - stuhl.0.x, tisch.0.z - stuhl.0.z);
    let (shx, shz) = half_size(stuhl.1, stuhl.0.rot);
    let (thx, thz) = half_size(tisch.1, tisch.0.rot);
    // Lengths along the look of the chair, then across it.
    let (hin, s_hin, t_hin) = (dx * vx + dz * vz, stuhl.1.tiefe * 0.5, quer(vz, thz, thx));
    let (seit, s_seit, t_seit) = (
        quer(vz, dx, dz).abs(),
        quer(vz, shx, shz),
        quer(vz, thx, thz),
    );
    let tief = s_hin + t_hin - hin;
    hin > 0.0 && tief <= stuhl.1.tiefe * DARUNTER + EPS && seit + s_seit <= t_seit + EPS
}

/// `a` for a look along z, else `b`.
fn quer(vz: f64, a: f64, b: f64) -> f64 {
    if vz == 0.0 { b } else { a }
}

/// Turns the chair and the toilet of starter homes stored before they were placed right.
pub fn richten(w: &mut Wohnungen) {
    for st in w.eintraege.values_mut() {
        drehen(&mut st.moebel);
    }
    for v in w.vorlagen.values_mut().flatten() {
        drehen(&mut v.moebel);
    }
}

fn drehen(moebel: &mut [Stueck]) {
    // (piece, its wrong turn, the partner it stood with, partner's distance along z)
    let faelle = [
        ("stuhl_schrott", 0, "tisch_schrott", 0.75, 0.85),
        ("toilette_schrott", 2, "waschbecken_schrott", -2.0, -0.5),
    ];
    for (teil, falsch, partner, von, bis) in faelle {
        for i in 0..moebel.len() {
            let m = &moebel[i];
            let passt = m.teil == teil
                && m.rot == falsch
                && moebel.iter().any(|p| {
                    p.teil == partner
                        && (p.x - m.x).abs() < 0.2
                        && (von..=bis).contains(&(p.z - m.z))
                });
            if passt {
                moebel[i].rot = (falsch + 2) % 4;
            }
        }
    }
}

#[cfg(test)]
#[path = "einrichtung_richtung_tests.rs"]
mod tests;
