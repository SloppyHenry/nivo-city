//! Performance budget of a map: the numbers and limits of the editor's budget bar
//! (`MapBudget`).

use crate::geo;
use crate::map::Map;
use crate::pack;
use crate::streets::{node_index, polyline};
use serde_json::{Value, json};

const MAX_BUILDINGS: f32 = 4200.0;
const MAX_PLANTS: f32 = 3000.0;
const MAX_LAMPS: f32 = 3200.0;
/// Area of a green space that counts as one plant (m2).
const GREEN_PER_PLANT: f32 = 100.0;
const METERS_PER_LAMP: f32 = 30.0;
const WARN_PERCENT: f32 = 85.0;
const FULL_PERCENT: f32 = 100.0;

pub fn measure(m: &Map) -> Value {
    let nodes = node_index(m);
    let meters: f32 = m
        .list("segmente")
        .iter()
        .filter(|s| matches!(s["kind"].as_str(), Some("strasse" | "bruecke")))
        .map(|s| geo::length(&polyline(s, &nodes)))
        .sum();
    let green: f32 = m
        .sub("gruen", "flaechen")
        .iter()
        .map(|a| (area(&pack::poly(a.get("points"))) / GREEN_PER_PLANT).round())
        .sum();
    let used = [
        (
            "houses",
            m.sub("gebaeude", "gesetzt").len() as f32,
            MAX_BUILDINGS,
        ),
        (
            "plants",
            m.sub("gruen", "objekte").len() as f32 + green,
            MAX_PLANTS,
        ),
        ("lights", meters / METERS_PER_LAMP, MAX_LAMPS),
    ];
    let mut out = serde_json::Map::new();
    let mut top = 0.0f32;
    for (k, n, max) in used {
        let p = 100.0 * n / max;
        top = top.max(p);
        out.insert(
            k.into(),
            json!({"used": n.round(), "limit": max, "percent": p.round()}),
        );
    }
    out.insert("percent".into(), json!(top.round()));
    let state = if top >= FULL_PERCENT {
        "over budget: the game may stutter, remove or thin out what is over its limit"
    } else if top >= WARN_PERCENT {
        "nearly full"
    } else {
        "ok"
    };
    out.insert("state".into(), json!(state));
    Value::Object(out)
}

fn area(p: &[geo::P]) -> f32 {
    if p.len() < 3 {
        return 0.0;
    }
    let sum: f32 = (0..p.len())
        .map(|i| {
            let (a, b) = (p[i], p[(i + 1) % p.len()]);
            a[0] * b[1] - b[0] * a[1]
        })
        .sum();
    sum.abs() * 0.5
}
