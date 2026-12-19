//! Pets in the home: where the animals at home sit and walk (free floor spots that keep clear
//! of furniture and walls, nearest the middle of the room first) and what a cared-for pet
//! adds to the home value (a few points: fed and loved animals make a home cosier).

use serde_json::{Value, json};

use super::einrichtung::{WohnungStand, half_size};
use super::einrichtung_wert as wert;
use super::moebel_katalog as kat;

/// Most points pets add to the home value.
pub const MAX_PUNKTE: i64 = 4;
/// Distance a pet keeps from furniture and walls (m).
const ABSTAND: f64 = 0.3;
/// Grid of the candidate spots (m) and the least distance between two pets.
const RASTER: f64 = 0.4;
const ZWISCHEN: f64 = 0.9;

/// Points of the pets at home in `tiere` (`{liste: [{ort, laune, wohnung}]}`): happy 2,
/// content 1, hungry or sad 0, at most [`MAX_PUNKTE`].
pub fn punkte(tiere: &Value) -> i64 {
    let p: i64 = tiere
        .get("liste")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter(|t| t.get("ort").and_then(Value::as_str) == Some("daheim"))
        .map(|t| match t.get("laune").and_then(Value::as_str) {
            Some("froh") => 2,
            Some("zufrieden") => 1,
            _ => 0,
        })
        .sum();
    p.min(MAX_PUNKTE)
}

/// Adds the pets' part to the home value `v` (the result of `wert::mit_besuch`): their points,
/// a tip for a hungry or sad pet, and the effects recomputed for the new total.
pub fn mit_tieren(v: &mut Value, tiere: &Value) {
    let liste: Vec<&Value> = tiere
        .get("liste")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter(|t| t.get("ort").and_then(Value::as_str) == Some("daheim"))
        .collect();
    let punkte = punkte(tiere);
    let alt = v["gesamt"].as_i64().unwrap_or(0);
    let neu = (alt + punkte).clamp(0, 100);
    v["gesamt"] = json!(neu);
    v["stufe"] = json!(wert::stufe(neu));
    v["wirkung"] = wert::wirkung(neu);
    if let Some(teile) = v["teile"].as_array_mut() {
        teile.push(
            json!({"id": "haustier", "name": "Haustier", "punkte": punkte, "max": MAX_PUNKTE}),
        );
    }
    let tipp = if liste.is_empty() {
        Some("Ein gepflegtes Haustier hebt den Wohnwert")
    } else if punkte < MAX_PUNKTE
        && liste.iter().any(|t| {
            matches!(
                t.get("laune").and_then(Value::as_str),
                Some("hungrig" | "traurig")
            )
        })
    {
        Some("Füttere und streichle dein Tier")
    } else {
        None
    };
    if let (Some(t), Some(tipps)) = (tipp, v["tipps"].as_array_mut()) {
        tipps.push(json!(t));
    }
}

type Rechteck = [f64; 4];

fn hindernisse(stand: &WohnungStand) -> Vec<Rechteck> {
    let mut out = super::wohnung_raum::hindernisse(&stand.typ);
    for m in stand
        .moebel
        .iter()
        .filter(|m| m.wand.is_empty() && m.auf.is_empty())
    {
        if let Some(d) = kat::moebel_by_id(&m.teil).filter(|d| d.montage == "boden") {
            let (hx, hz) = half_size(d, m.rot);
            out.push([m.x - hx, m.z - hz, m.x + hx, m.z + hz]);
        }
    }
    for w in &stand.waende {
        out.push([
            w.x0.min(w.x1) - 0.1,
            w.z0.min(w.z1) - 0.1,
            w.x0.max(w.x1) + 0.1,
            w.z0.max(w.z1) + 0.1,
        ]);
    }
    out
}

fn frei(p: [f64; 2], hindernisse: &[Rechteck]) -> bool {
    hindernisse.iter().all(|r| {
        p[0] < r[0] - ABSTAND
            || p[0] > r[2] + ABSTAND
            || p[1] < r[1] - ABSTAND
            || p[1] > r[3] + ABSTAND
    })
}

/// Up to `n` spots `[x, z]` (room coordinates) for pets at home: free floor, clear of every
/// piece and wall, spaced apart, the ones nearest the middle of the room first.
pub fn plaetze(stand: &WohnungStand, n: usize) -> Vec<[f64; 2]> {
    let spec = kat::raum(&stand.typ);
    let hind = hindernisse(stand);
    let (hb, ht) = (spec.breite * 0.5 - 0.5, spec.tiefe * 0.5 - 0.5);
    let mut kandidaten = Vec::new();
    let mut x = -hb;
    while x <= hb {
        let mut z = -ht;
        while z <= ht {
            if frei([x, z], &hind) {
                kandidaten.push([x, z]);
            }
            z += RASTER;
        }
        x += RASTER;
    }
    let mitte = |p: &[f64; 2]| p[0] * p[0] + p[1] * p[1];
    kandidaten.sort_by(|a, b| mitte(a).total_cmp(&mitte(b)).then(a[0].total_cmp(&b[0])));
    let mut out: Vec<[f64; 2]> = Vec::new();
    for k in kandidaten {
        if out.len() >= n {
            break;
        }
        if out
            .iter()
            .all(|o| (o[0] - k[0]).hypot(o[1] - k[1]) >= ZWISCHEN)
        {
            out.push(k);
        }
    }
    out
}

#[cfg(test)]
#[path = "einrichtung_haustier_tests.rs"]
mod tests;
