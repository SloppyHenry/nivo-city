//! The subway as JSON for the answers of the tools.

use crate::map::Map;
use crate::metro::check::Finding;
use crate::metro::doc::{Doc, Hall, Service, Stretch};
use crate::metro::line::Line;
use crate::metro::shafts::shafts;
use crate::metro::site::Site;
use crate::metro::words::words;
use crate::subway;
use serde_json::{Value, json};

fn r1(v: f64) -> f64 {
    (v * 10.0).round() / 10.0
}

pub fn finding(doc: &Doc, f: &Finding) -> Value {
    let w = words(doc, f);
    json!({"id": w.id, "severity": if w.error { "fehler" } else { "hinweis" }, "text": w.text,
        "advice": w.advice, "x": r1(f.x), "z": r1(f.z)})
}

/// One sentence per finding with its place and advice.
pub fn reasons(doc: &Doc, all: &[&Finding]) -> String {
    let mut out: Vec<String> = Vec::new();
    for f in all.iter().take(6) {
        let w = words(doc, f);
        out.push(format!(
            "{} (x {:.0}, z {:.0}) {}",
            w.text, f.x, f.z, w.advice
        ));
    }
    out.join(" | ")
}

pub fn station(doc: &Doc, h: &Hall, site: Option<&Site>) -> Value {
    let s = &h.station;
    let id = Some(s.id);
    let joined = |t: &&Stretch| t.track.a.map(|e| e.0) == id || t.track.b.map(|e| e.0) == id;
    let tracks: Vec<u32> = doc
        .stretches
        .iter()
        .filter(joined)
        .map(|t| t.track.id)
        .collect();
    let lines: Vec<&str> = doc
        .services
        .iter()
        .filter(|l| l.stops.contains(&s.id))
        .map(|l| l.name.as_str())
        .collect();
    let exits: Vec<Value> = shafts(h)
        .iter()
        .zip(["a", "b", "c", "d"])
        .filter(|(q, _)| q.used)
        .map(|(q, n)| json!({"place": n, "x": r1(q.x), "z": r1(q.z)}))
        .collect();
    let mut out = json!({"id": s.id, "name": h.name, "x": r1(s.x), "z": r1(s.z),
        "heading": s.h.to_degrees().rem_euclid(360.0).round(), "modules": (s.len / 16.0).round(),
        "wall": h.wall, "exits": exits, "tracks": tracks, "lines": lines, "rail_y": r1(s.y)});
    if let Some(site) = site {
        out["depth"] = json!(r1(site.surface(s.x, s.z) - s.y));
    }
    out
}

/// Stations whose middle is `wanted`, at most `limit`.
pub fn stations(
    map: &Map,
    limit: usize,
    wanted: &dyn Fn([f32; 2]) -> bool,
) -> Result<Vec<Value>, String> {
    let doc = subway::read(map)?;
    let near = |h: &&Hall| wanted([h.station.x as f32, h.station.z as f32]);
    let halls = doc.halls.iter().filter(near).take(limit);
    Ok(halls.map(|h| station(&doc, h, None)).collect())
}

pub fn track(doc: &Doc, t: &Stretch) -> Value {
    let line = Line::stored(&doc.net(), &t.track, &t.profile);
    let all = (0..line.pieces.len()).flat_map(|i| line.sections(i, 4.0));
    let deepest = all.map(|q| q.y).fold(f64::MAX, f64::min);
    let radius = line.radius();
    let points: Vec<Value> = t
        .track
        .points
        .iter()
        .map(|p| json!([r1(p.node.x), r1(p.node.z)]))
        .collect();
    json!({"id": t.track.id, "from": t.track.a.map(|e| e.0), "to": t.track.b.map(|e| e.0),
        "length": line.length().round(), "points": points,
        "min_radius": if radius < 5000.0 { json!(radius.round()) } else { json!("straight") },
        "steepest_percent": r1(100.0 * line.profile.steepest()), "deepest_rail_y": r1(deepest)})
}

pub fn line(l: &Service) -> Value {
    json!({"id": l.id, "name": l.name, "color": l.color, "stops": l.stops,
        "headway": l.headway, "cars": l.cars, "train": l.train})
}

/// Everything: stations, tracks, lines and findings.
pub fn all(doc: &Doc, site: &Site, found: &[Finding]) -> Value {
    let halls = doc.halls.iter().map(|h| station(doc, h, Some(site)));
    json!({"stations": halls.collect::<Vec<_>>(),
        "tracks": doc.stretches.iter().map(|t| track(doc, t)).collect::<Vec<_>>(),
        "lines": doc.services.iter().map(line).collect::<Vec<_>>(),
        "findings": found.iter().map(|f| finding(doc, f)).collect::<Vec<_>>()})
}

/// Short form for `map_overview`.
pub fn overview(doc: &Doc) -> Value {
    let net = doc.net();
    let length = |t: &Stretch| Line::stored(&net, &t.track, &t.profile).length();
    let lines = doc
        .services
        .iter()
        .map(|l| json!({"id": l.id, "name": l.name, "color": l.color, "stops": l.stops.len()}));
    json!({"stations": doc.halls.len(), "tracks": doc.stretches.len(),
        "track_length_m": doc.stretches.iter().map(length).sum::<f64>().round(),
        "lines": lines.collect::<Vec<_>>()})
}
