//! The game's catalog (street classes, building models, plants, kinds, limits), exported
//! by `tools/map_mcp/export_catalog.gd` into `data/catalog.json` and embedded here.

use serde_json::Value;
use std::sync::OnceLock;

const RAW: &str = include_str!("../data/catalog.json");

pub struct StreetClass {
    pub name: String,
    pub index: usize,
    pub road_width: f32,
    pub sidewalk: f32,
    pub max_grade: f32,
    pub min_radius: f32,
    /// Rounding half window of crests and sags (m).
    pub round: f32,
    /// Pedestrian zone: models of [`Catalog::spans_lane`] may stand on it.
    pub on_foot: bool,
}

pub struct Catalog {
    pub raw: Value,
    pub classes: Vec<StreetClass>,
}

pub fn get() -> &'static Catalog {
    static C: OnceLock<Catalog> = OnceLock::new();
    C.get_or_init(|| {
        let raw: Value = serde_json::from_str(RAW).expect("embedded catalog.json");
        let classes = raw["street_classes"]
            .as_array()
            .into_iter()
            .flatten()
            .map(|c| StreetClass {
                name: c["name"].as_str().unwrap_or("").to_string(),
                index: c["index"].as_u64().unwrap_or(0) as usize,
                road_width: f(&c["road_width"]),
                sidewalk: f(&c["sidewalk"]),
                max_grade: f(&c["max_grade"]),
                min_radius: f(&c["min_radius"]),
                round: f(&c["round"]),
                on_foot: c["on_foot"].as_bool().unwrap_or(false),
            })
            .collect();
        Catalog { raw, classes }
    })
}

fn f(v: &Value) -> f32 {
    v.as_f64().unwrap_or(0.0) as f32
}

impl Catalog {
    pub fn class(&self, name: &str) -> Option<&StreetClass> {
        self.classes.iter().find(|c| c.name == name)
    }

    /// Class index of a segment like `MapCheckPack` (unknown: GRID).
    pub fn class_index(&self, name: &str) -> usize {
        self.class(name)
            .or_else(|| self.class("GRID"))
            .map_or(0, |c| c.index)
    }

    /// Roadway width of a segment like `MapGeometry.width_of`.
    pub fn width_of(&self, seg: &Value) -> f32 {
        match seg.get("kind").and_then(Value::as_str) {
            Some("gleis") => 3.0,
            Some("bruecke") => 12.0,
            _ => seg
                .get("class")
                .and_then(Value::as_str)
                .and_then(|c| self.class(c))
                .map_or(3.0, |c| c.road_width),
        }
    }

    /// Road half width plus sidewalk (`StreetGraph.band_half`).
    pub fn band_half(&self, seg: &Value) -> f32 {
        let side = seg
            .get("class")
            .and_then(Value::as_str)
            .and_then(|c| self.class(c))
            .map_or(0.0, |c| c.sidewalk);
        self.width_of(seg) * 0.5
            + if seg.get("kind").and_then(Value::as_str) == Some("strasse") {
                side
            } else {
                0.0
            }
    }

    /// Footprint rectangle (x, z, w, d) of a building model in local xz.
    pub fn building_rect(&self, key: &str) -> Option<[f32; 4]> {
        let r = self.raw["buildings"]["models"]
            .get(key)?
            .get("rect")?
            .as_array()?;
        Some([0, 1, 2, 3].map(|i| r.get(i).map_or(0.0, f)))
    }

    /// Whether a building model may stand on or across a pedestrian zone.
    pub fn spans_lane(&self, key: &str) -> bool {
        self.raw["buildings"]["over_lanes"]
            .as_array()
            .is_some_and(|l| l.iter().any(|k| k == key))
    }

    /// Whether a street segment is a pedestrian zone.
    pub fn on_foot(&self, seg: &Value) -> bool {
        let class = seg.get("class").and_then(Value::as_str);
        class.and_then(|c| self.class(c)).is_some_and(|c| c.on_foot)
    }

    pub fn has_plant(&self, key: &str) -> bool {
        self.raw["plants"]["labels"].get(key).is_some()
            || self.raw["plants"]["aliases"].get(key).is_some()
            || self.raw["plants"]["presets"]
                .as_object()
                .is_some_and(|p| p.values().any(|a| a["mix"].get(key).is_some()))
    }

    pub fn list_of(&self, path: &[&str]) -> Vec<String> {
        let mut v = &self.raw;
        for p in path {
            v = &v[*p];
        }
        v.as_array()
            .into_iter()
            .flatten()
            .filter_map(|s| s.as_str().map(String::from))
            .collect()
    }

    pub fn num(&self, path: &[&str], default: f32) -> f32 {
        let mut v = &self.raw;
        for p in path {
            v = &v[*p];
        }
        v.as_f64().map_or(default, |x| x as f32)
    }
}

/// Model keys of `MapValidator.KEY_PATTERN`: `[a-z0-9_]+(/[a-z0-9_]+)+`.
pub fn valid_key(key: &str) -> bool {
    let parts: Vec<&str> = key.split('/').collect();
    parts.len() >= 2
        && parts.iter().all(|p| {
            !p.is_empty()
                && p.bytes()
                    .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'_')
        })
}
