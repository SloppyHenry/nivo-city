//! Map library tools: list, create (templates like the editor's "Neue Karte"), copy, open,
//! save, undo/redo and map settings.

use super::*;
use crate::catalog;
use crate::live::EDITOR;
use crate::map::Map;
use crate::sculpt;
use crate::store::{self, make_id};
use crate::street_add::{self, NewStreet};

pub fn specs() -> Vec<Value> {
    vec![
        spec(
            "map_list",
            "List the player maps (id, display name, counts, load errors), the bundled maps that can be copied and the map open in the game's editor (id @editor, if its live connection is on).",
            json!({}),
            &[],
        ),
        spec(
            "map_create",
            "Create a new map like the editor's 'Neue Karte' dialog and open it (not saved yet). Templates: leer (empty land), hauptachsen (two main axes), generiert (generated terrain).",
            json!({
                "name": p_str("Display name, e.g. 'Hafenstadt'."),
                "map": p_str("Optional id (folder name, a-z A-Z 0-9 _ -, max 40); derived from the name if left out."),
                "size_km": {"type": "integer", "enum": [1, 2, 3, 5], "description": "1 = 1.1 km, 2 = 2.1 km, 3 = 2.9 x 1.9 km, 5 = 5 x 5 km (default 1)."},
                "template": p_enum("Start content (default leer).", &["leer", "hauptachsen", "generiert"]),
                "seed": {"type": "integer", "description": "Random seed (default 1)."},
            }),
            &["name"],
        ),
        spec(
            "map_copy",
            "Copy a player map or a bundled map (e.g. 'neontal') into a new player map and open it.",
            json!({"source": p_str("Id of the map to copy."), "name": p_str("Display name of the copy."), "map": p_str("Optional id of the copy.")}),
            &["source", "name"],
        ),
        spec(
            "map_open",
            "Open a player map (reload from disk with discard=true, dropping unsaved changes).",
            json!({"map": p_map(), "discard": {"type": "boolean"}}),
            &["map"],
        ),
        spec(
            "map_save",
            "Write karte.json (checked format, atomic) and vorschau.png of the map. For @editor the editor saves its own map.",
            json!({"map": p_map(), "overwrite": {"type": "boolean", "description": "Replace the file even if it changed on disk since it was opened."}}),
            &["map"],
        ),
        spec(
            "map_undo",
            "Undo (or redo) the last change of the map.",
            json!({"map": p_map(), "redo": {"type": "boolean"}}),
            &["map"],
        ),
        spec(
            "map_set",
            "Change map settings: display name, seed, grade limits per street class. Not on '@editor': there the player does it.",
            json!({"map": p_map(), "name": p_str("Display name."), "seed": {"type": "integer"},
                "max_grade": {"type": "object", "description": "Street class name -> grade limit (0.01-0.7), e.g. {\"MAIN\": 0.08}.", "additionalProperties": {"type": "number"}}}),
            &["map"],
        ),
    ]
}

pub fn call(s: &mut Session, name: &str, a: &Value) -> Option<Out> {
    Some(match name {
        "map_list" => list(s),
        "map_create" => create(s, a),
        "map_copy" => copy(s, a),
        "map_open" => open(s, a),
        "map_save" => id_arg(a).and_then(|id| {
            let path = s.save(id, b_or(a, "overwrite", false))?;
            text(json!({"saved": path, "id": id}))
        }),
        "map_undo" => id_arg(a).and_then(|id| {
            let left = s.undo(id, b_or(a, "redo", false))?;
            text(json!({"ok": true, "steps_left": left}))
        }),
        "map_set" => set(s, a),
        _ => return None,
    })
}

fn summary(m: &Map) -> Value {
    json!({
        "name": m.name(),
        "streets": m.list("segmente").len(),
        "houses": m.sub("gebaeude", "gesetzt").len(),
        "plants": m.sub("gruen", "objekte").len(),
        "terrain": m.terrain.is_some(),
        "bounds": m.bounds(),
    })
}

fn list(s: &mut Session) -> Out {
    let mut maps = Vec::new();
    for id in s.cfg.user_maps() {
        let entry = match store::read_map(&s.cfg.maps_dir.join(&id)).and_then(Map::from_value) {
            Ok(m) => json!({"id": id, "ok": true, "info": summary(&m)}),
            Err(e) => json!({"id": id, "ok": false, "error": e}),
        };
        maps.push(entry);
    }
    let open: Vec<Value> = s
        .open
        .iter()
        .map(|(k, o)| json!({"id": k, "unsaved_changes": o.dirty}))
        .collect();
    let editor = match s.live.ask("info", json!({})) {
        Ok(v) => json!({"map": EDITOR, "name": v["name"], "file": v["id"]}),
        Err(e) => json!(e),
    };
    text(
        json!({"editor": editor, "maps_dir": s.cfg.maps_dir.display().to_string(), "maps": maps,
        "bundled": s.cfg.bundled(), "open": open}),
    )
}

fn new_id(s: &Session, a: &Value, display: &str) -> Result<String, String> {
    let id = match a.get("map").and_then(Value::as_str) {
        Some(id) => id.to_string(),
        None => make_id(&s.cfg, display),
    };
    let dir = s.cfg.user_dir(&id)?;
    if dir.exists() || s.open.contains_key(&id) {
        return Err(format!("map {id:?} exists already; choose another id"));
    }
    Ok(id)
}

fn display(a: &Value) -> Result<String, String> {
    let n = s(a, "name")?.trim();
    if n.is_empty() || n.chars().count() > 200 {
        return Err("name: 1-200 characters".into());
    }
    Ok(n.to_string())
}

fn create(s: &mut Session, a: &Value) -> Out {
    let name = display(a)?;
    let id = new_id(s, a, &name)?;
    let cat = catalog::get();
    let km = a.get("size_km").and_then(Value::as_i64).unwrap_or(1);
    let size = cat.raw["templates"]["sizes_km"][km.to_string()]
        .as_array()
        .cloned()
        .ok_or("size_km: 1, 2, 3 or 5")?;
    let size = [0, 1].map(|i| size.get(i).and_then(Value::as_f64).unwrap_or(1100.0) as f32);
    let seed = a.get("seed").and_then(Value::as_i64).unwrap_or(1);
    let half = cat.num(&["templates", "half_extent_max"], 452.0);
    let mut map = Map::blank(&name, size, seed, half);
    match s_or(a, "template", "leer") {
        "leer" => {}
        "hauptachsen" => axes(&mut map)?,
        "generiert" => {
            let g = &cat.raw["templates"]["generated"];
            sculpt::generate(
                &mut map,
                &json!({"seed": seed, "huegel": g["huegel"], "relief": g["berge"], "taeler": g["taeler"]}),
            )?;
        }
        t => return Err(format!("unknown template {t}")),
    }
    let info = summary(&map);
    s.insert(&id, map, true);
    text(json!({"created": id, "info": info, "saved": false}))
}

/// `MapTemplates._cross`: two MAIN axes through the centre, with nodes every quarter.
fn axes(map: &mut Map) -> Result<(), String> {
    let b = map.bounds();
    let half = (b[2] - b[0]) * 0.5 - 60.0;
    let n = catalog::get().num(&["templates", "axis_nodes"], 5.0) as usize;
    let step = 2.0 * half / (n - 1) as f32;
    for (k, horizontal) in [(0, true), (1, false)] {
        let pts: Vec<P> = (0..n)
            .map(|i| {
                let v = -half + i as f32 * step;
                if horizontal { [v, 0.0] } else { [0.0, v] }
            })
            .collect();
        for (i, w) in pts.windows(2).enumerate() {
            let label = if k == 0 { "Waagerechte" } else { "Senkrechte" };
            let st = NewStreet {
                pts: w.to_vec(),
                class: "MAIN".into(),
                kind: "strasse".into(),
                name: format!("{label} {}", i + 1),
                name_en: String::new(),
                bauart: None,
                rel: Vec::new(),
            };
            street_add::add(map, &st)?;
        }
    }
    Ok(())
}

fn copy(s: &mut Session, a: &Value) -> Out {
    let src = super::s(a, "source")?;
    let name = display(a)?;
    let id = new_id(s, a, &name)?;
    if src == EDITOR {
        s.get(src)?;
    }
    let mut map = if let Some(o) = s.open.get(src) {
        Map::from_value(o.map.to_value())?
    } else if s
        .cfg
        .user_dir(src)
        .is_ok_and(|d| d.join(store::FILE).is_file())
    {
        Map::from_value(store::read_map(&s.cfg.user_dir(src)?)?)?
    } else if let Some(dir) = s.cfg.bundled_dir(src) {
        Map::from_value(store::read_map(&dir)?)?
    } else {
        return Err(format!(
            "no map {src:?} (player or bundled; bundled maps need --game-dir)"
        ));
    };
    map.doc.insert("name".into(), json!(name));
    let info = summary(&map);
    s.insert(&id, map, true);
    text(json!({"created": id, "from": src, "info": info, "saved": false}))
}

fn open(s: &mut Session, a: &Value) -> Out {
    let id = id_arg(a)?;
    if b_or(a, "discard", false) {
        s.open.remove(id);
    }
    let o = s.get(id)?;
    text(json!({"open": id, "unsaved_changes": o.dirty, "info": summary(&o.map)}))
}

/// Classes a map stores its own grade limit for (`StreetGrades.STORED` in the game).
const STORED_GRADES: usize = 12;

fn set(s: &mut Session, a: &Value) -> Out {
    let id = id_arg(a)?.to_string();
    if id == EDITOR {
        return Err("map settings of the open map are changed in the editor".into());
    }
    let name = a.get("name").map(|_| display(a)).transpose()?;
    s.edit(&id, |m| {
        if let Some(n) = name {
            m.doc.insert("name".into(), json!(n));
        }
        if let Some(seed) = a.get("seed").and_then(Value::as_i64) {
            m.doc.insert("startwert".into(), json!(seed));
        }
        if let Some(g) = a.get("max_grade").and_then(Value::as_object) {
            let cat = catalog::get();
            let mut list: Vec<f32> = crate::pack::grades(m);
            list.truncate(STORED_GRADES);
            for (k, v) in g {
                let c = cat.class(k).ok_or(format!("unknown street class {k}"))?;
                let v = v.as_f64().ok_or("max_grade: numbers expected")? as f32;
                *(list.get_mut(c.index)).ok_or(format!("{k} has a fixed limit"))? =
                    v.clamp(0.01, 0.7);
            }
            m.doc.insert("max_steigung".into(), json!(list));
        }
        Ok(())
    })?;
    text(json!({"ok": true, "info": summary(&s.get(&id)?.map)}))
}
