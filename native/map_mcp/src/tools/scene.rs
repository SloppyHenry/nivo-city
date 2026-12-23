//! Tools for whole districts and moods: fill zones with houses, street furniture, growth by
//! rules, time of day, weather and the map border.

use super::*;
use crate::catalog::{self, valid_key};
use crate::change::list_mut;
use crate::furniture::{self, Along};
use crate::geo;
use crate::greenery::scatter::Area;
use crate::options;
use crate::place::{self, Row};
use crate::streets::num;

pub fn specs() -> Vec<Value> {
    let cat = catalog::get();
    let own = |k: &str| cat.list_of(&["options", k]);
    let (weather, seasons) = (own("weather"), own("seasons"));
    let names = |v: &'static [&'static str]| v;
    let strs = |v: &[String]| v.iter().map(|s| json!(s)).collect::<Vec<_>>();
    vec![
        spec(
            "zone_fill",
            "Fill zones with rows of houses along their streets, following each zone's style, storeys and density (like the editor's 'Viertel füllen'). Park zones stay empty; no houses in no-go areas. Draw streets and zones first.",
            json!({"map": p_map(), "zones": {"type": "array", "items": {"type": "integer"}, "description": "Zone indices (default all)."},
                "replace": {"type": "boolean", "description": "Remove the houses in the zone first (default false)."},
                "gap": p_num("Gap between houses in m (default 2)."), "max": {"type": "integer", "description": "Houses per zone (default 400)."},
                "seed": {"type": "integer"}}),
            &["map"],
        ),
        spec(
            "furniture_place",
            "Place street furniture (keys strasse/..., see catalog plants): near a street it snaps to the sidewalk and faces the roadway.",
            json!({"map": p_map(), "items": {"type": "array", "items": {"type": "object", "properties": {
                "key": p_str("e.g. strasse/parkbank"), "x": p_num("x"), "z": p_num("z"), "rot": p_num("Only to override the direction.")},
                "required": ["key", "x", "z"]}}}),
            &["map", "items"],
        ),
        spec(
            "furniture_along_street",
            "Place one kind of street furniture along streets at an even distance (lamps, benches, bins, bollards ...).",
            json!({"map": p_map(), "key": p_str("e.g. strasse/laterne_alt"),
                "segments": {"type": "array", "items": {"type": "integer"}, "description": "Segment ids (default: every street)."},
                "spacing": p_num("m (4-200, default 25)."), "side": p_enum("Default both.", names(&["left", "right", "both"])),
                "end_clear": p_num("Free length at each end, for junctions (default 14)."), "max": {"type": "integer", "description": "Default 500."}}),
            &["map", "key"],
        ),
        spec(
            "plants_grow",
            "Let nature grow by rules: trees, meadow, bushes, rock on steep slopes and reed at the shore, away from streets and houses. Painting twice adds nothing.",
            json!({"map": p_map(), "area": p_box("Box, or give x/z/radius."), "x": p_num("x"), "z": p_num("z"), "radius": p_num("m (default 40)."),
                "preset": p_enum("Mix.", names(&["park", "wald", "wiese"])), "density": p_num("Per 100 m² (0.1-6, default 2).")}),
            &["map", "preset"],
        ),
        spec(
            "map_options",
            "Set time of day, clock speed, weather, season and how the world ends at the border. Only given values change; without any it returns the current ones.",
            json!({"map": p_map(), "hour": {"type": "integer", "description": "Night hours only: 20-23, 0-5."},
                "clock_speed": {"type": "number", "enum": cat.raw["options"]["speeds"], "description": "0 = time stands still."},
                "weather": {"type": "string", "enum": strs(&weather)}, "season": {"type": "string", "enum": strs(&seasons)},
                "edge": p_enum("Border: sea, mountains, hazy plain or none. Shapes the terrain near the border.", names(&["none", "meer", "berge", "dunst"])),
                "edge_width": p_num("Width of the shaped strip in m (40-600, default 160).")}),
            &["map"],
        ),
    ]
}

pub fn call(s: &mut Session, name: &str, a: &Value) -> Option<Out> {
    Some(match name {
        "zone_fill" => edit(s, a, &|m| zone_fill(m, a)),
        "furniture_place" => edit(s, a, &|m| furniture_place(m, a)),
        "furniture_along_street" => edit(s, a, &|m| furniture_along(m, a)),
        "plants_grow" => edit(s, a, &|m| grow(m, a)),
        "map_options" => edit(s, a, &|m| map_options(m, a)),
        _ => return None,
    })
}

/// Models of a zone: its style (or that of its kind) within its storeys.
fn zone_keys(z: &Value) -> Vec<String> {
    let cat = catalog::get();
    let fill = &cat.raw["zone_fill"];
    let art = z["art"].as_str().unwrap_or("frei");
    let own = z["stil"].as_str().filter(|s| !s.is_empty());
    let home = cat.raw["buildings"]["home"].as_str().unwrap_or("");
    let style = own
        .or(fill["styles"][art].as_str())
        .or(fill["styles"]["wohnen"].as_str())
        .unwrap_or("");
    let fl = |i: usize, d: f64| z["geschosse"][i].as_f64().unwrap_or(d);
    let (lo, hi) = (fl(0, 0.0), fl(1, 60.0));
    let floor = fill["floor_m"].as_f64().unwrap_or(3.0);
    let mut keys = cat.list_of(&["buildings", "cities", home, style]);
    keys.retain(|k| {
        let h = &cat.raw["buildings"]["models"][k.as_str()]["height"];
        let n = (h.as_f64().unwrap_or(floor) / floor).round().max(1.0);
        n >= lo && n <= hi
    });
    keys
}

fn zone_fill(m: &mut Map, a: &Value) -> Result<Value, String> {
    let zones: Vec<Value> = m.list("zonen").to_vec();
    let polys: Vec<Vec<P>> = zones
        .iter()
        .map(|z| crate::pack::poly(z.get("punkte")))
        .collect();
    let want: Option<Vec<usize>> = a.get("zones").and_then(Value::as_array).map(|v| {
        v.iter()
            .filter_map(Value::as_u64)
            .map(|i| i as usize)
            .collect()
    });
    if zones.is_empty()
        || want
            .as_ref()
            .is_some_and(|w| w.iter().any(|i| *i >= zones.len()))
    {
        return Err("no such zone; add one with zone_add".into());
    }
    let stop = furniture::no_go(m);
    let mut out = Vec::new();
    for (i, z) in zones.iter().enumerate() {
        if want.as_ref().is_some_and(|w| !w.contains(&i)) {
            continue;
        }
        // Where zones overlap, the last one lies on top.
        let mine = |p: P| polys.iter().rposition(|q| geo::inside(q, p)) == Some(i);
        if b_or(a, "replace", false) {
            list_mut(m, "houses")?.retain(|h| !mine([num(h, "x"), num(h, "z")]));
        }
        let keys = zone_keys(z);
        let note = if z["art"] == json!("park") {
            "park: no houses"
        } else if keys.is_empty() {
            "no model fits style and storeys"
        } else {
            ""
        };
        if !note.is_empty() {
            out.push(json!({"zone": i, "placed": 0, "note": note}));
            continue;
        }
        let within = |p: P| mine(p) && !stop.iter().any(|q| geo::inside(q, p));
        let row = Row {
            segments: None,
            keys,
            sides: vec![1.0, -1.0],
            gap: f_or(a, "gap", 2.0)?.clamp(0.0, 50.0),
            end_clear: 12.0,
            seed: a.get("seed").and_then(Value::as_i64).unwrap_or(1) + i as i64,
            max: a
                .get("max")
                .and_then(Value::as_u64)
                .unwrap_or(400)
                .min(5000) as usize,
            within: Some(&within),
            density: z["dichte"].as_f64().unwrap_or(1.0) as f32,
        };
        let n = place::houses_along(m, &row)?;
        out.push(json!({"zone": i, "name": z["name"], "placed": n}));
    }
    Ok(json!({"zones": out}))
}

fn furniture_key(key: &str) -> Result<(), String> {
    if key.starts_with("strasse/") && valid_key(key) && catalog::get().has_plant(key) {
        Ok(())
    } else {
        Err(format!(
            "unknown street furniture {key}; see catalog plants, filter 'strasse'"
        ))
    }
}

fn furniture_place(m: &mut Map, a: &Value) -> Result<Value, String> {
    let list = a
        .get("items")
        .and_then(Value::as_array)
        .ok_or("items missing")?;
    if list.len() > 5000 {
        return Err("at most 5000 items per call".into());
    }
    let mut out = Vec::new();
    for e in list {
        let key = s(e, "key")?;
        furniture_key(key)?;
        let rot = match e.get("rot") {
            Some(Value::Number(_)) => Some(f(e, "rot")?),
            _ => None,
        };
        out.push(furniture::place(m, key, [f(e, "x")?, f(e, "z")?], rot)?);
    }
    Ok(json!({"placed": out}))
}

fn furniture_along(m: &mut Map, a: &Value) -> Result<Value, String> {
    let key = s(a, "key")?;
    furniture_key(key)?;
    let list = a.get("segments").and_then(Value::as_array);
    let al = Along {
        key,
        segments: list.map(|v| v.iter().filter_map(Value::as_i64).collect()),
        spacing: f_or(a, "spacing", 25.0)?.clamp(4.0, 200.0),
        sides: match s_or(a, "side", "both") {
            "left" => vec![1.0],
            "right" => vec![-1.0],
            _ => vec![1.0, -1.0],
        },
        end_clear: f_or(a, "end_clear", 14.0)?.clamp(0.0, 100.0),
        max: a
            .get("max")
            .and_then(Value::as_u64)
            .unwrap_or(500)
            .min(5000) as usize,
    };
    Ok(json!({"placed": furniture::along(m, &al)}))
}

fn grow(m: &mut Map, a: &Value) -> Result<Value, String> {
    let shape = match area(a, "area")? {
        Some(b) => Area::Rect((b[0], b[1]), (b[2], b[3])),
        None => {
            let r = f_or(a, "radius", 40.0)?.clamp(2.0, 1000.0);
            Area::Circle((f(a, "x")?, f(a, "z")?), r)
        }
    };
    if let Area::Rect(p, q) = shape
        && (q.0 - p.0) * (q.1 - p.1) > 4.0e6
    {
        return Err("at most 4 km² per call".into());
    }
    let density = f_or(a, "density", 2.0)?.clamp(0.1, 6.0);
    Ok(json!({"placed": furniture::grow(m, shape, density, s(a, "preset")?)?}))
}

fn map_options(m: &mut Map, a: &Value) -> Result<Value, String> {
    let mut set = Vec::new();
    for (arg, key) in [
        ("hour", "uhrzeit"),
        ("clock_speed", "tempo"),
        ("weather", "wetter"),
        ("season", "jahreszeit"),
    ] {
        if let Some(v) = a.get(arg).filter(|v| !v.is_null()) {
            set.push((key, v.clone()));
        }
    }
    if !set.is_empty() {
        options::set_environment(m, &set)?;
    }
    if let Some(e) = a.get("edge").and_then(Value::as_str) {
        let w = catalog::get().raw["options"]["edge_width"].clone();
        let lim = |i: usize, d: f64| w[i].as_f64().unwrap_or(d) as f32;
        let width = f_or(a, "edge_width", lim(1, 160.0))?.clamp(lim(0, 40.0), lim(2, 600.0));
        options::set_edge(m, if e == "none" { "" } else { e }, width)?;
    }
    Ok(options::current(m))
}
