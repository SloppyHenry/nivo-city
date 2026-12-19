//! Home value (Wohnwert, 0–100) of a furnished apartment, in traceable parts with a tip each:
//! variety (sleeping, sitting, cooking, bath, light, decor, plants), room (not crammed),
//! light (lamps for the floor area) and the worth of the pieces. Visitor ratings
//! (`einrichtung_besuch.rs`) add up to a few points. Its effects: a longer and stronger rest
//! bonus after sleeping, a premium on sale and rent of a bought apartment, standing for the
//! owner when someone visits, and small furnishing goals with a reward.

use serde_json::{Value, json};

use super::einrichtung::{WohnungStand, half_size};
use super::moebel_katalog::{self as kat, MoebelDef};

/// Areas of a home: id, name, tip when missing.
pub const BEREICHE: &[(&str, &str, &str)] = &[
    ("schlafen", "Schlafen", "Es fehlt ein Bett"),
    ("sitzen", "Sitzen", "Es fehlt ein Platz zum Sitzen"),
    ("kochen", "Kochen", "Es fehlt eine Küche"),
    ("bad", "Bad", "Es fehlt ein Bad"),
    ("licht", "Licht", "Es fehlt eine Lampe"),
    ("deko", "Deko", "Es fehlt Deko oder ein Bild an der Wand"),
    ("pflanzen", "Pflanzen", "Es fehlt eine Pflanze"),
];
const VIELFALT_JE: i64 = 5;
const SCHROTT_JE: i64 = 2;
const PLATZ_MAX: i64 = 20;
const LICHT_MAX: i64 = 15;
const WERT_MAX: i64 = 30;
/// Visitor ratings add at most this many points.
pub const BEWERTUNG_MAX: i64 = 5;
/// Floor share covered by pieces that still feels free, and from which it is crammed.
const FREI_BIS: f64 = 0.35;
const VOLL_AB: f64 = 0.65;
/// Floor area one lamp lights (m²).
const QM_JE_LAMPE: f64 = 12.0;
/// Sum of piece prices for no worth points, and for all.
const WERT_NULL: f64 = 600.0;
const WERT_VOLL: f64 = 9000.0;

/// Area of catalog piece `d`, `""` for none.
pub fn bereich(d: &MoebelDef) -> &'static str {
    let id = d.id.as_str();
    let hat = |t: &[&str]| t.iter().any(|x| id.contains(x));
    match super::einrichtung_nutzung::nutzung(d) {
        "schlafen" => return "schlafen",
        "sitzen" => return "sitzen",
        "lampe" => return "licht",
        _ => {}
    }
    if d.untergruppe == "kueche" || hat(&["herd", "kuehlschrank", "kueche", "kochnische", "spuele"])
    {
        "kochen"
    } else if d.untergruppe == "bad" || hat(&["toilette", "badewanne", "dusche", "waschbecken"]) {
        "bad"
    } else if d.untergruppe == "pflanze" || hat(&["pflanze"]) {
        "pflanzen"
    } else if matches!(d.untergruppe.as_str(), "deko" | "kunst" | "bilder")
        || hat(&["bild", "gemaelde", "poster"])
    {
        "deko"
    } else {
        ""
    }
}

/// The home value of `stand` with `bewertung` (average visitor stars ×10, 0 = none).
pub fn wohnwert(stand: &WohnungStand, bewertung: i64) -> Value {
    let spec = kat::raum(&stand.typ);
    let flaeche = (spec.breite * spec.tiefe).max(1.0);
    let defs: Vec<&MoebelDef> = stand
        .moebel
        .iter()
        .filter_map(|m| kat::moebel_by_id(&m.teil))
        .collect();
    let mut teile = Vec::new();
    let mut tipps = Vec::new();
    let mut summe = 0;
    for &(id, name, tipp) in BEREICHE {
        let da = defs.iter().any(|d| bereich(d) == id);
        // Starter scrap only half counts: a better piece of the area earns the rest.
        let gut = defs
            .iter()
            .any(|d| bereich(d) == id && !d.id.ends_with("_schrott"));
        if !da {
            tipps.push(tipp);
        }
        summe += match (da, gut) {
            (_, true) => VIELFALT_JE,
            (true, false) => SCHROTT_JE,
            _ => 0,
        };
        teile.push(json!({"id": id, "name": name, "da": da, "gut": gut}));
    }
    let vielfalt = summe;
    let platz = platz_punkte(stand, flaeche);
    if platz < PLATZ_MAX / 2 {
        tipps.push("Der Raum ist zugestellt");
    }
    let lampen = defs
        .iter()
        .filter(|d| bereich(d) == "licht")
        .map(|d| if d.id.ends_with("_schrott") { 0.5 } else { 1.0 })
        .sum::<f64>();
    let licht =
        ((lampen / (flaeche / QM_JE_LAMPE).ceil()).min(1.0) * LICHT_MAX as f64).round() as i64;
    if licht < LICHT_MAX && lampen > 0.0 {
        tipps.push("Für diese Fläche fehlt noch eine Lampe");
    }
    let preise: i64 = defs.iter().map(|d| d.preis).sum();
    let wert = wert_punkte(preise);
    if wert < WERT_MAX / 2 {
        tipps.push("Bessere Möbel heben den Wert");
    }
    let sterne = (bewertung.clamp(0, 50) * BEWERTUNG_MAX + 25) / 50;
    let gesamt = (vielfalt + platz + licht + wert + sterne).clamp(0, 100);
    json!({
        "gesamt": gesamt,
        "stufe": stufe(gesamt),
        "bereiche": teile,
        "teile": [
            {"id": "vielfalt", "name": "Vielfalt", "punkte": vielfalt, "max": VIELFALT_JE * BEREICHE.len() as i64},
            {"id": "platz", "name": "Platz", "punkte": platz, "max": PLATZ_MAX},
            {"id": "licht", "name": "Licht", "punkte": licht, "max": LICHT_MAX},
            {"id": "wert", "name": "Wert der Stücke", "punkte": wert, "max": WERT_MAX},
            {"id": "besuch", "name": "Besucher", "punkte": sterne, "max": BEWERTUNG_MAX},
        ],
        "tipps": tipps,
    })
}

/// Average visitor stars ×10 of `stand` (0 = no rating yet).
pub fn bewertung(stand: &WohnungStand) -> i64 {
    let n = stand.bewertungen.len() as i64;
    if n == 0 {
        return 0;
    }
    stand.bewertungen.values().sum::<i64>() * 10 / n
}

/// The home value with the visitors' ratings of `stand`.
pub fn mit_besuch(stand: &WohnungStand) -> Value {
    let mut v = wohnwert(stand, bewertung(stand));
    v["sterne"] = json!(bewertung(stand) as f64 / 10.0);
    v["bewertungen"] = json!(stand.bewertungen.len());
    let g = v["gesamt"].as_i64().unwrap_or(0);
    v["wirkung"] = wirkung(g);
    v
}

/// What home value `g` does: rest bonus, premium and standing.
pub fn wirkung(g: i64) -> Value {
    let (prozent, sekunden) = erholung(g);
    json!({
        "erholung_prozent": prozent, "erholung_sekunden": sekunden,
        "aufschlag": aufschlag(g), "besuch_ruf": besuch_ruf(g),
    })
}

/// Just the number.
pub fn gesamt(stand: &WohnungStand, bewertung: i64) -> i64 {
    wohnwert(stand, bewertung)["gesamt"].as_i64().unwrap_or(0)
}

fn platz_punkte(stand: &WohnungStand, flaeche: f64) -> i64 {
    let belegt: f64 = stand
        .moebel
        .iter()
        .filter(|m| m.auf.is_empty() && m.wand.is_empty())
        .filter_map(|m| kat::moebel_by_id(&m.teil).map(|d| (m, d)))
        .filter(|(_, d)| d.montage == "boden")
        .map(|(m, d)| {
            let (hx, hz) = half_size(d, m.rot);
            4.0 * hx * hz
        })
        .sum();
    let anteil = belegt / flaeche;
    let frei = ((VOLL_AB - anteil) / (VOLL_AB - FREI_BIS)).clamp(0.0, 1.0);
    (frei * PLATZ_MAX as f64).round() as i64
}

fn wert_punkte(preise: i64) -> i64 {
    let p = preise as f64;
    if p <= WERT_NULL {
        return 0;
    }
    let t = (p / WERT_NULL).ln() / (WERT_VOLL / WERT_NULL).ln();
    (t.min(1.0) * WERT_MAX as f64).round() as i64
}

/// Name of the value range.
pub fn stufe(gesamt: i64) -> &'static str {
    match gesamt {
        ..=19 => "Spelunke",
        20..=39 => "Bude",
        40..=59 => "Wohnung",
        60..=79 => "Gemütlich",
        _ => "Traumwohnung",
    }
}

/// Rest bonus after sleeping in a home of value `wert`: (percent more pay, seconds).
pub fn erholung(wert: i64) -> (i64, i64) {
    let w = wert.clamp(0, 100);
    (5 + w / 5, 1200 + w * 24)
}

/// Premium on sale price and rent of a bought apartment (percent).
pub fn aufschlag(wert: i64) -> i64 {
    wert.clamp(0, 100) / 5
}

/// Standing the owner gains when someone visits.
pub fn besuch_ruf(wert: i64) -> i64 {
    1 + wert.clamp(0, 100) / 34
}

#[cfg(test)]
#[path = "einrichtung_wert_tests.rs"]
mod tests;
