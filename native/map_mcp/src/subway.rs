//! The subway of a map (`ubahn`): reading, storing and what surrounds it. Shapes, rules and
//! German texts are the game's own (`native/rust/src/metro`).

use crate::catalog;
use crate::levels::{self, Ground};
use crate::map::Map;
use crate::map_check::water::Water;
use crate::metro::check::{self, Finding, Kind};
use crate::metro::doc::Doc;
use crate::metro::site::{Road, Site};
use crate::streets::id;
use crate::{pack, shore};
use serde_json::Value;
use std::collections::HashMap;

const KEY: &str = "ubahn";

/// The stored subway; empty if the map has none.
pub fn read(map: &Map) -> Result<Doc, String> {
    match map.doc.get(KEY) {
        None => Ok(Doc::default()),
        Some(v) => {
            Doc::read(v).map_err(|e| format!("the subway of this map is broken: {}", e.join("; ")))
        }
    }
}

pub fn store(map: &mut Map, doc: &Doc) {
    if doc.halls.is_empty() && doc.stretches.is_empty() && doc.services.is_empty() {
        map.doc.remove(KEY);
    } else {
        map.doc.insert(KEY.into(), doc.write());
    }
}

/// Streets with the heights the game gives them, water with its bed, and houses.
pub fn site(map: &Map) -> Site {
    let cat = catalog::get();
    let segs: HashMap<i64, &Value> = map
        .list("segmente")
        .iter()
        .filter_map(|s| Some((id(s)?, s)))
        .collect();
    let mut roads = Vec::new();
    for l in levels::network(map, &Ground::of(map)) {
        let Some(seg) = segs.get(&l.id) else { continue };
        let kind = seg.get("kind").and_then(Value::as_str).unwrap_or("");
        roads.push(Road {
            half: cat.width_of(seg) * 0.5,
            band: cat.band_half(seg),
            forced: l.forced,
            driven: kind != "parkweg",
            main: kind == "strasse",
            line: l.pts,
        });
    }
    let input = pack::input(map);
    Site::new(with_floors(map, input.water), &roads, &input.houses)
}

/// The harbour basins are only outlines in the file: puts their floor into the heights.
fn with_floors(map: &Map, mut water: Water) -> Water {
    for (cells, floor) in map.terrain.iter().flat_map(shore::floors) {
        for c in cells {
            if let Some(h) = water.heights.get_mut(c as usize) {
                *h = h.min(floor);
            }
        }
    }
    water
}

/// All findings of the subway; none without one.
pub fn findings(map: &Map) -> Result<(Doc, Vec<Finding>), String> {
    let doc = read(map)?;
    if doc.halls.is_empty() && doc.stretches.is_empty() && doc.services.is_empty() {
        return Ok((doc, Vec::new()));
    }
    let all = check::check(&doc, &site(map));
    Ok((doc, all))
}

/// Tells two findings apart, whatever they measured.
pub fn key(f: &Finding) -> (u8, u32, i64) {
    let what = match f.kind {
        Kind::House | Kind::Road | Kind::Water | Kind::Blocked | Kind::NoTrack => f.value as i64,
        _ => 0,
    };
    (f.kind as u8, f.id, what)
}
