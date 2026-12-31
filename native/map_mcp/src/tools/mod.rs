//! Tool registry: every tool has a name, a description and a JSON schema; calls return MCP
//! content (text with JSON, or a PNG image). Errors come back as `isError` results so the
//! model can read and fix them.

mod build;
mod curve;
mod edit;
mod ground;
mod inspect;
mod items;
mod maps;
mod metro;
mod places;
mod scene;
mod shore;

use crate::geo::P;
use crate::map::Map;
use crate::session::Session;
use base64::Engine;
use serde_json::{Value, json};

pub const INSTRUCTIONS: &str = "Builds maps for the game Nivo City. Coordinates are meters in the xz \
plane (x east, z south, y up), rotations are degrees. Typical flow: map_create (or map_copy), \
terrain_generate or water tools, street_add / street_grid, zone_add and zone_fill, stops and places, \
plants, a subway below wide streets (metro_station_add), player_start_set, map_check, map_preview, then map_save. To correct something, change it \
(street_change, street_node_move, items_change) instead of removing it. Nothing reaches the disk before map_save. The map id @editor is the map open in the running game's \
map editor (only while the player has switched on the live connection): changes show up there at once, \
the player watches, can pause or stop you and can undo everything. Work there in many small steps, \
so that the player can follow. Use catalog to \
find street classes, building models and plants.";

pub type Out = Result<Vec<Value>, String>;

pub fn list() -> Vec<Value> {
    let mut v = maps::specs();
    v.extend(inspect::specs());
    v.extend(build::specs());
    v.extend(curve::specs());
    v.extend(items::specs());
    v.extend(places::specs());
    v.extend(ground::specs());
    v.extend(shore::specs());
    v.extend(edit::specs());
    v.extend(metro::specs());
    v.extend(scene::specs());
    v
}

pub fn call(s: &mut Session, name: &str, args: &Value) -> Value {
    if let Some(e) = unknown_arg(&specs(), name, args) {
        return json!({"content": [{"type": "text", "text": e}], "isError": true});
    }
    s.live.begin(name, args);
    let r = maps::call(s, name, args)
        .or_else(|| inspect::call(s, name, args))
        .or_else(|| build::call(s, name, args))
        .or_else(|| curve::call(s, name, args))
        .or_else(|| items::call(s, name, args))
        .or_else(|| places::call(s, name, args))
        .or_else(|| ground::call(s, name, args))
        .or_else(|| shore::call(s, name, args))
        .or_else(|| edit::call(s, name, args))
        .or_else(|| metro::call(s, name, args))
        .or_else(|| scene::call(s, name, args))
        .unwrap_or_else(|| Err(format!("unknown tool {name}")));
    match r {
        Ok(content) => json!({"content": content}),
        Err(e) => json!({"content": [{"type": "text", "text": e}], "isError": true}),
    }
}

/// A misspelt parameter would be dropped silently and the call would do something else than
/// asked, so it is refused with the names the tool knows.
fn unknown_arg(specs: &[Value], name: &str, args: &Value) -> Option<String> {
    let spec = specs.iter().find(|t| t["name"] == name)?;
    let known = spec["inputSchema"]["properties"].as_object()?;
    let bad = args.as_object()?.keys().find(|k| !known.contains_key(*k))?;
    let names: Vec<&str> = known.keys().map(String::as_str).collect();
    Some(format!(
        "unknown parameter {bad} of {name}; it takes: {}",
        names.join(", ")
    ))
}

/// Runs one change on the map named in `a` (undoable, rolled back on an error).
pub fn edit(s: &mut Session, a: &Value, f: &dyn Fn(&mut Map) -> Result<Value, String>) -> Out {
    let id = id_arg(a)?.to_string();
    s.edit(&id, |m| f(m)).and_then(text)
}

/// Tool definition.
pub fn spec(name: &str, description: &str, props: Value, required: &[&str]) -> Value {
    json!({
        "name": name,
        "description": description,
        "inputSchema": {"type": "object", "properties": props, "required": required,
            "additionalProperties": false},
    })
}

pub fn text(v: Value) -> Out {
    Ok(vec![
        json!({"type": "text", "text": serde_json::to_string_pretty(&v).unwrap_or_default()}),
    ])
}

pub fn image(png: &[u8], caption: Value) -> Out {
    let data = base64::engine::general_purpose::STANDARD.encode(png);
    Ok(vec![
        json!({"type": "image", "data": data, "mimeType": "image/png"}),
        json!({"type": "text", "text": caption.to_string()}),
    ])
}

// ---- argument helpers -------------------------------------------------------------------

pub fn s<'a>(a: &'a Value, k: &str) -> Result<&'a str, String> {
    a.get(k)
        .and_then(Value::as_str)
        .ok_or(format!("argument {k} (text) missing"))
}

pub fn s_or<'a>(a: &'a Value, k: &str, d: &'a str) -> &'a str {
    a.get(k).and_then(Value::as_str).unwrap_or(d)
}

pub fn f(a: &Value, k: &str) -> Result<f32, String> {
    let v = a
        .get(k)
        .and_then(Value::as_f64)
        .ok_or(format!("argument {k} (number) missing"))?;
    finite(v as f32, k)
}

pub fn f_or(a: &Value, k: &str, d: f32) -> Result<f32, String> {
    match a.get(k) {
        None | Some(Value::Null) => Ok(d),
        Some(_) => f(a, k),
    }
}

pub fn b_or(a: &Value, k: &str, d: bool) -> bool {
    a.get(k).and_then(Value::as_bool).unwrap_or(d)
}

/// Every coordinate stays within the world limit of +-20 km (`MapData.LIMIT`).
pub fn finite(v: f32, k: &str) -> Result<f32, String> {
    if v.is_finite() && v.abs() <= 20_000.0 {
        Ok(v)
    } else {
        Err(format!("{k}: number out of range (finite, within +-20000)"))
    }
}

/// List of `[x, z]` points (also `{x, z}` objects).
pub fn points(a: &Value, k: &str, min: usize) -> Result<Vec<P>, String> {
    let list = a
        .get(k)
        .and_then(Value::as_array)
        .ok_or(format!("argument {k} (point list) missing"))?;
    if list.len() < min || list.len() > 5000 {
        return Err(format!("{k}: {min} to 5000 points expected"));
    }
    list.iter()
        .map(|p| {
            let (x, z) = match p {
                Value::Array(v) => (
                    v.first().and_then(Value::as_f64),
                    v.get(1).and_then(Value::as_f64),
                ),
                Value::Object(_) => (
                    p.get("x").and_then(Value::as_f64),
                    p.get("z").and_then(Value::as_f64),
                ),
                _ => (None, None),
            };
            match (x, z) {
                (Some(x), Some(z)) => Ok([finite(x as f32, k)?, finite(z as f32, k)?]),
                _ => Err(format!("{k}: point [x, z] expected")),
            }
        })
        .collect()
}

/// Optional box `{x0, z0, x1, z1}` (sorted).
pub fn area(a: &Value, k: &str) -> Result<Option<[f32; 4]>, String> {
    let Some(b) = a.get(k).filter(|v| !v.is_null()) else {
        return Ok(None);
    };
    let (x0, z0, x1, z1) = (f(b, "x0")?, f(b, "z0")?, f(b, "x1")?, f(b, "z1")?);
    Ok(Some([x0.min(x1), z0.min(z1), x0.max(x1), z0.max(z1)]))
}

pub fn id_arg(a: &Value) -> Result<&str, String> {
    s(a, "map")
}

/// Schema snippets.
pub fn p_map() -> Value {
    json!({"type": "string", "description": "Map id (folder name under the maps folder), or @editor for the map open in the running editor."})
}

pub fn p_points(d: &str) -> Value {
    json!({"type": "array", "description": d,
        "items": {"type": "array", "items": {"type": "number"}, "minItems": 2, "maxItems": 2}})
}

pub fn p_box(d: &str) -> Value {
    json!({"type": "object", "description": d, "properties": {
        "x0": {"type": "number"}, "z0": {"type": "number"},
        "x1": {"type": "number"}, "z1": {"type": "number"}},
        "required": ["x0", "z0", "x1", "z1"]})
}

pub fn p_num(d: &str) -> Value {
    json!({"type": "number", "description": d})
}

pub fn p_str(d: &str) -> Value {
    json!({"type": "string", "description": d})
}

pub fn p_enum(d: &str, vals: &[&str]) -> Value {
    json!({"type": "string", "description": d, "enum": vals})
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn misspelt_parameters_are_refused() {
        let list = [spec("t", "d", json!({"map": {}, "x": {}}), &["map"])];
        let said = unknown_arg(&list, "t", &json!({"map": "a", "X": 1}));
        assert_eq!(
            said.as_deref(),
            Some("unknown parameter X of t; it takes: map, x")
        );
        assert!(unknown_arg(&list, "t", &json!({"map": "a", "x": 1})).is_none());
        assert!(unknown_arg(&list, "other", &json!({"y": 1})).is_none());
    }
}
