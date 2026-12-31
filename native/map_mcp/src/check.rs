//! Map check: the game's own rules (`map_check::rules::check`, same as the editor's
//! "Bereit zum Spielen?" list, texts and severities from the game catalog) plus a few checks
//! of this server that the editor prevents while placing (houses on streets, overlapping
//! houses, unknown models).

use crate::catalog::{self, valid_key};
use crate::geo::{self, P};
use crate::house_snap::rules::overlaps;
use crate::map::Map;
use crate::pack;
use crate::streets::{node_index, num, polyline};
use serde_json::{Value, json};

pub struct Finding {
    pub id: String,
    pub severity: String,
    pub text: String,
    pub at: P,
}

impl Finding {
    pub fn json(&self) -> Value {
        json!({"id": self.id, "severity": self.severity, "text": self.text,
            "x": (self.at[0] * 10.0).round() / 10.0, "z": (self.at[1] * 10.0).round() / 10.0})
    }
}

pub fn run(map: &Map) -> Vec<Finding> {
    let mut out = game_rules(map);
    out.extend(houses(map));
    out.extend(plants(map));
    out.extend(subway(map));
    out
}

fn game_rules(map: &Map) -> Vec<Finding> {
    let cat = catalog::get();
    let kinds = cat.raw["check"]["kinds"]
        .as_array()
        .cloned()
        .unwrap_or_default();
    let steep = cat.num(&["check", "steep_factor"], 1.5);
    let inp = pack::input(map);
    crate::map_check::rules::check(&inp)
        .into_iter()
        .filter_map(|f| {
            let k = f.kind as usize;
            let def = kinds.get(k)?;
            let mut severity = def["severity"].as_str().unwrap_or("hinweis").to_string();
            if k == 2 && f.a <= f.b * steep {
                severity = "hinweis".into();
            }
            Some(Finding {
                id: def["id"].as_str().unwrap_or("").to_string(),
                severity,
                text: text(def["text"].as_str().unwrap_or(""), k, f.a, f.b),
                at: [f.x, f.z],
            })
        })
        .collect()
}

/// `MapCheckText.text_for`: fills the placeholders of the German text.
fn text(t: &str, kind: usize, a: f32, b: f32) -> String {
    let pct = |v: f32| format!("{:.1}", v * 100.0).replace('.', ",");
    let vals: Vec<String> = match kind {
        1 => vec![(a as i64).to_string()],
        2 => vec![pct(a), pct(b)],
        3 => vec![
            (a.round() as i64).to_string(),
            (b.round() as i64).to_string(),
        ],
        4 | 10 | 14 => vec![(b.round() as i64).to_string()],
        15 => vec![(a as i64 + 1).to_string(), (b as i64 + 1).to_string()],
        _ => vec![],
    };
    let mut out = String::new();
    let mut it = vals.into_iter();
    let mut chars = t.chars().peekable();
    while let Some(c) = chars.next() {
        if c == '%' {
            match chars.next() {
                Some('%') => out.push('%'),
                Some(_) => out.push_str(&it.next().unwrap_or_default()),
                None => out.push('%'),
            }
        } else {
            out.push(c);
        }
    }
    out
}

fn extra(id: &str, severity: &str, text: String, at: P) -> Finding {
    Finding {
        id: id.into(),
        severity: severity.into(),
        text,
        at,
    }
}

/// Footprints of the placed houses (unknown models: 10 x 10 m).
pub fn house_polys(map: &Map) -> Vec<(String, [P; 4])> {
    let cat = catalog::get();
    map.sub("gebaeude", "gesetzt")
        .iter()
        .map(|h| {
            let key = h
                .get("key")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string();
            let rect = cat.building_rect(&key).unwrap_or([-5.0, -5.0, 10.0, 10.0]);
            let poly = geo::footprint([num(h, "x"), num(h, "z")], num(h, "rot"), rect);
            (key, poly)
        })
        .collect()
}

/// Street bands at ground level: centre line pieces, half width with sidewalk, roadway half.
pub fn bands(map: &Map) -> Vec<(P, P, f32, f32)> {
    bands_where(map, |_| true)
}

/// Like [`bands`] without the pedestrian zones, for models that may stand on them.
pub fn bands_off_lanes(map: &Map) -> Vec<(P, P, f32, f32)> {
    bands_where(map, |s| !catalog::get().on_foot(s))
}

fn bands_where(map: &Map, wanted: impl Fn(&Value) -> bool) -> Vec<(P, P, f32, f32)> {
    let cat = catalog::get();
    let nodes = node_index(map);
    let mut out = Vec::new();
    for s in map.list("segmente") {
        if s.get("bauart").is_some() || !wanted(s) {
            continue;
        }
        let (half, road) = (cat.band_half(s), cat.width_of(s) * 0.5);
        for w in polyline(s, &nodes).windows(2) {
            out.push((w[0], w[1], half, road));
        }
    }
    out
}

fn houses(map: &Map) -> Vec<Finding> {
    let cat = catalog::get();
    let polys = house_polys(map);
    let (all, open) = (bands(map), bands_off_lanes(map));
    let mut out = Vec::new();
    for (i, (key, poly)) in polys.iter().enumerate() {
        let c = centre(poly);
        if !valid_key(key) || cat.building_rect(key).is_none() {
            out.push(extra(
                "modell_unbekannt",
                "fehler",
                format!("Unbekanntes Gebäudemodell „{key}“."),
                c,
            ));
        }
        let bands = if cat.spans_lane(key) { &open } else { &all };
        let on = |inset: f32, road_only: bool| {
            bands.iter().any(|(a, b, band, road)| {
                let half = if road_only { *road } else { *band };
                geo::poly_near_seg(poly, *a, *b, half - inset)
            })
        };
        if on(0.2, true) {
            let text = "Gebäude steht auf der Fahrbahn.".into();
            out.push(extra("haus_auf_strasse", "fehler", text, c));
        } else if on(0.2, false) {
            let text = "Gebäude ragt in den Gehweg.".into();
            out.push(extra("haus_auf_gehweg", "hinweis", text, c));
        }
        if polys[..i].iter().any(|(_, q)| overlaps(poly, q)) {
            out.push(extra(
                "haeuser_ueberlappen",
                "hinweis",
                "Gebäude überlappen sich.".into(),
                c,
            ));
        }
    }
    out.truncate(150);
    out
}

fn plants(map: &Map) -> Vec<Finding> {
    let cat = catalog::get();
    let bands = bands(map);
    let mut out = Vec::new();
    let mut on_street = 0;
    for o in map.sub("gruen", "objekte") {
        let key = o.get("key").and_then(Value::as_str).unwrap_or("");
        let p = [num(o, "x"), num(o, "z")];
        if !valid_key(key) || !cat.has_plant(key) {
            out.push(extra(
                "pflanze_unbekannt",
                "fehler",
                format!("Unbekanntes Grün-Objekt „{key}“."),
                p,
            ));
        }
        let hit = bands
            .iter()
            .any(|(a, b, _, road)| geo::dist(geo::closest(p, *a, *b).0, p) < *road);
        let hangs = o.get("y").and_then(Value::as_f64).unwrap_or(0.0) > 0.0;
        if hit && !hangs && on_street < 50 {
            on_street += 1;
            out.push(extra(
                "pflanze_auf_strasse",
                "hinweis",
                "Pflanze steht auf der Fahrbahn.".into(),
                p,
            ));
        }
    }
    out
}

fn subway(map: &Map) -> Vec<Finding> {
    let (doc, found) = match crate::subway::findings(map) {
        Ok(f) => f,
        Err(e) => return vec![extra("ubahn_kaputt", "fehler", e, [0.0, 0.0])],
    };
    let one = |f: &crate::metro::check::Finding| {
        let w = crate::metro::words::words(&doc, f);
        let severity = if w.error { "fehler" } else { "hinweis" };
        extra(w.id, severity, w.text, [f.x as f32, f.z as f32])
    };
    found.iter().map(one).collect()
}

fn centre(poly: &[P; 4]) -> P {
    geo::lerp(poly[0], poly[2], 0.5)
}

#[cfg(test)]
mod tests {
    #[test]
    fn german_text_placeholders() {
        let t = super::text(
            "Steigung %s %% über der Grenze von %s %% der Straßenklasse.",
            2,
            0.123,
            0.08,
        );
        assert_eq!(
            t,
            "Steigung 12,3 % über der Grenze von 8,0 % der Straßenklasse."
        );
    }
}
