//! Tools for houses and greenery, and for removing anything placed.

use super::*;
use crate::catalog::{self, valid_key};
use crate::geo;
use crate::map::Map;
use crate::place::{self, Row, Scatter};
use crate::streets::{num, r2};

const CATEGORIES: [&str; 7] = [
    "houses",
    "plants",
    "green_areas",
    "stops",
    "zones",
    "places",
    "starts",
];

pub fn specs() -> Vec<Value> {
    vec![
        spec(
            "houses_place",
            "Place houses at exact spots. rot = yaw in degrees; the model front (local -z) faces rot+180.",
            json!({"map": p_map(), "houses": {"type": "array", "items": {"type": "object", "properties": {
                "key": p_str("Building model, see catalog buildings."), "x": p_num("x"), "z": p_num("z"), "rot": p_num("Degrees.")},
                "required": ["key", "x", "z"]}}}),
            &["map", "houses"],
        ),
        spec(
            "houses_along_street",
            "Fill street sides with rows of houses, fronts to the street on the sidewalk edge (like the editor's snapping). Skips raised or lowered streets and spots on streets, in water, on other houses and outside the bounds.",
            json!({"map": p_map(),
                "segments": {"type": "array", "items": {"type": "integer"}, "description": "Segment ids (default: every street)."},
                "keys": {"type": "array", "items": {"type": "string"}, "description": "Models to choose from at random."},
                "quarter": p_str("Instead of keys: a catalog tab of the home city (e.g. 'ALTSTADT')."),
                "side": p_enum("Default both.", &["left", "right", "both"]),
                "gap": p_num("Gap between houses in m (default 2)."),
                "end_clear": p_num("Free length at each street piece end, for junctions (default 12)."),
                "max": {"type": "integer", "description": "At most this many houses, spread over the streets (default 500)."},
                "seed": {"type": "integer"}}),
            &["map"],
        ),
        spec(
            "plants_place",
            "Place single plants or decoration objects (catalog plants).",
            json!({"map": p_map(), "plants": {"type": "array", "items": {"type": "object", "properties": {
                "key": p_str("Model key."), "x": p_num("x"), "z": p_num("z"), "rot": p_num("Degrees."), "scale": p_num("Default 1.")},
                "required": ["key", "x", "z"]}}}),
            &["map", "plants"],
        ),
        spec(
            "plants_scatter",
            "Scatter plants in a polygon (density per 100 m², minimum distance), away from streets, houses and water. Keys default to a preset mix (park, wald, wiese).",
            json!({"map": p_map(), "polygon": p_points("Area [[x, z], ...]."),
                "keys": {"type": "array", "items": {"type": "string"}}, "preset": p_enum("Mix of the editor presets.", &["park", "wald", "wiese", "allee", "hecke"]),
                "density": p_num("Plants per 100 m² (0.05-4, default 1)."), "min_dist": p_num("m (default 4)."), "seed": {"type": "integer"}}),
            &["map", "polygon"],
        ),
        spec(
            "green_area_add",
            "Add a green area of a preset (the game fills it with plants itself, like the editor's area brush).",
            json!({"map": p_map(), "polygon": p_points("Area [[x, z], ...]."), "preset": p_enum("Preset.", &["park", "wald", "wiese", "allee", "hecke"]), "seed": {"type": "integer"}}),
            &["map", "polygon", "preset"],
        ),
        spec(
            "items_remove",
            "Remove things of one category within 'radius' of (x, z), inside 'area', or all.",
            json!({"map": p_map(), "category": p_enum("What.", &CATEGORIES), "x": p_num("x"), "z": p_num("z"),
                "radius": p_num("m (default 5)."), "area": p_box("Box."), "all": {"type": "boolean"}}),
            &["map", "category"],
        ),
    ]
}

pub fn call(s: &mut Session, name: &str, a: &Value) -> Option<Out> {
    Some(match name {
        "houses_place" => edit(s, a, &|m| houses_place(m, a)),
        "houses_along_street" => edit(s, a, &|m| along(m, a)),
        "plants_place" => edit(s, a, &|m| plants_place(m, a)),
        "plants_scatter" => edit(s, a, &|m| scatter(m, a)),
        "green_area_add" => edit(s, a, &|m| green_area(m, a)),
        "items_remove" => edit(s, a, &|m| remove(m, a)),
        _ => return None,
    })
}

fn houses_place(m: &mut Map, a: &Value) -> Result<Value, String> {
    let list = a
        .get("houses")
        .and_then(Value::as_array)
        .ok_or("houses missing")?;
    let cat = catalog::get();
    let mut n = 0;
    for h in list {
        let key = s(h, "key")?;
        if !valid_key(key) || cat.building_rect(key).is_none() {
            return Err(format!(
                "unknown building model {key}; see catalog buildings"
            ));
        }
        let rot = f_or(h, "rot", 0.0)?.rem_euclid(360.0);
        m.sub_mut("gebaeude", "gesetzt")
            .push(json!({"key": key, "x": r2(f(h, "x")?), "z": r2(f(h, "z")?), "rot": r2(rot)}));
        n += 1;
    }
    Ok(json!({"placed": n}))
}

fn keys_of(a: &Value, quarter_default: bool) -> Result<Vec<String>, String> {
    let cat = catalog::get();
    if let Some(k) = a.get("keys").and_then(Value::as_array) {
        let keys: Vec<String> = k
            .iter()
            .filter_map(Value::as_str)
            .map(String::from)
            .collect();
        if let Some(bad) = keys.iter().find(|k| cat.building_rect(k).is_none()) {
            return Err(format!("unknown building model {bad}"));
        }
        if !keys.is_empty() {
            return Ok(keys);
        }
    }
    let home = cat.raw["buildings"]["home"].as_str().unwrap_or("");
    let tabs = &cat.raw["buildings"]["cities"][home];
    let tab = match a.get("quarter").and_then(Value::as_str) {
        Some(q) => q.to_string(),
        None if quarter_default => tabs
            .as_object()
            .and_then(|o| o.keys().next().cloned())
            .unwrap_or_default(),
        None => String::new(),
    };
    let keys = cat.list_of(&["buildings", "cities", home, &tab]);
    if keys.is_empty() {
        return Err(format!(
            "no models for quarter {tab:?}; see catalog buildings"
        ));
    }
    Ok(keys)
}

fn along(m: &mut Map, a: &Value) -> Result<Value, String> {
    let sides = match s_or(a, "side", "both") {
        "left" => vec![1.0],
        "right" => vec![-1.0],
        _ => vec![1.0, -1.0],
    };
    let row = Row {
        segments: a
            .get("segments")
            .and_then(Value::as_array)
            .map(|v| v.iter().filter_map(Value::as_i64).collect()),
        keys: keys_of(a, true)?,
        sides,
        gap: f_or(a, "gap", 2.0)?.clamp(0.0, 50.0),
        end_clear: f_or(a, "end_clear", 12.0)?.clamp(0.0, 100.0),
        seed: a.get("seed").and_then(Value::as_i64).unwrap_or(1),
        max: a
            .get("max")
            .and_then(Value::as_u64)
            .unwrap_or(500)
            .min(5000) as usize,
    };
    Ok(json!({"placed": place::houses_along(m, &row)?}))
}

fn plant_keys(a: &Value) -> Result<Vec<String>, String> {
    let cat = catalog::get();
    if let Some(k) = a.get("keys").and_then(Value::as_array) {
        let keys: Vec<String> = k
            .iter()
            .filter_map(Value::as_str)
            .map(String::from)
            .collect();
        if let Some(bad) = keys.iter().find(|k| !valid_key(k) || !cat.has_plant(k)) {
            return Err(format!("unknown plant {bad}; see catalog plants"));
        }
        if !keys.is_empty() {
            return Ok(keys);
        }
    }
    let preset = s_or(a, "preset", "park");
    let mix = cat.raw["plants"]["presets"][preset]["mix"]
        .as_object()
        .ok_or(format!("unknown preset {preset}"))?;
    Ok(mix.keys().cloned().collect())
}

fn plants_place(m: &mut Map, a: &Value) -> Result<Value, String> {
    let list = a
        .get("plants")
        .and_then(Value::as_array)
        .ok_or("plants missing")?;
    let cat = catalog::get();
    for p in list {
        let key = s(p, "key")?;
        if !valid_key(key) || !cat.has_plant(key) {
            return Err(format!("unknown plant {key}; see catalog plants"));
        }
        let o = json!({"key": key, "x": r2(f(p, "x")?), "z": r2(f(p, "z")?),
            "rot": r2(f_or(p, "rot", 0.0)?.rem_euclid(360.0)), "scale": f_or(p, "scale", 1.0)?.clamp(0.2, 4.0)});
        m.sub_mut("gruen", "objekte").push(o);
    }
    Ok(json!({"placed": list.len()}))
}

fn scatter(m: &mut Map, a: &Value) -> Result<Value, String> {
    let sc = Scatter {
        poly: points(a, "polygon", 3)?,
        keys: plant_keys(a)?,
        density: f_or(a, "density", 1.0)?.clamp(0.05, 4.0),
        min_dist: f_or(a, "min_dist", 4.0)?.clamp(0.5, 50.0),
        seed: a.get("seed").and_then(Value::as_i64).unwrap_or(1),
    };
    Ok(json!({"placed": place::scatter(m, &sc)}))
}

fn green_area(m: &mut Map, a: &Value) -> Result<Value, String> {
    let preset = s(a, "preset")?;
    let mut area = catalog::get().raw["plants"]["presets"]
        .get(preset)
        .cloned()
        .ok_or(format!("unknown preset {preset}"))?;
    let pts: Vec<Value> = points(a, "polygon", 3)?
        .iter()
        .map(|p| json!([r2(p[0]), r2(p[1])]))
        .collect();
    area["points"] = Value::Array(pts);
    area["seed"] = json!(a.get("seed").and_then(Value::as_i64).unwrap_or(1));
    m.sub_mut("gruen", "flaechen").push(area);
    Ok(json!({"areas": m.sub("gruen", "flaechen").len()}))
}

fn remove(m: &mut Map, a: &Value) -> Result<Value, String> {
    let all = b_or(a, "all", false);
    let b = area(a, "area")?;
    let near = match (a.get("x"), a.get("z")) {
        (Some(_), Some(_)) => Some(([f(a, "x")?, f(a, "z")?], f_or(a, "radius", 5.0)?)),
        _ => None,
    };
    if !all && b.is_none() && near.is_none() {
        return Err("give x/z, area or all".into());
    }
    let hit = |p: P| {
        all || b.is_some_and(|b| p[0] >= b[0] && p[0] <= b[2] && p[1] >= b[1] && p[1] <= b[3])
            || near.is_some_and(|(q, r)| geo::dist(p, q) <= r)
    };
    let spot = |v: &Value| -> P {
        let pts = crate::pack::poly(v.get("punkte").or(v.get("points")));
        if pts.is_empty() {
            [num(v, "x"), num(v, "z")]
        } else {
            let n = pts.len() as f32;
            [
                pts.iter().map(|p| p[0]).sum::<f32>() / n,
                pts.iter().map(|p| p[1]).sum::<f32>() / n,
            ]
        }
    };
    let list = match s(a, "category")? {
        "houses" => m.sub_mut("gebaeude", "gesetzt"),
        "plants" => m.sub_mut("gruen", "objekte"),
        "green_areas" => m.sub_mut("gruen", "flaechen"),
        "stops" => m.list_mut("haltepunkte"),
        "zones" => m.list_mut("zonen"),
        "places" => m.list_mut("orte"),
        "starts" => m.list_mut("starts"),
        c => return Err(format!("unknown category {c}")),
    };
    let before = list.len();
    list.retain(|v| !hit(spot(v)));
    Ok(json!({"removed": before - list.len()}))
}
