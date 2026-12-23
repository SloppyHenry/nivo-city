//! Map options of the editor's map settings: time of day and weather (`umgebung`) and how the
//! world ends at the border (`rand`, with the terrain step of the game's `map_edge`).

use crate::catalog;
use crate::map::Map;
use crate::map_edge::shape::{Kind, shape};
use crate::sculpt::{keep_mask, margin, refit_streets};
use serde_json::{Value, json};

/// Current values with the defaults of the game filled in.
pub fn current(map: &Map) -> Value {
    let mut env = catalog::get().raw["options"]["defaults"].clone();
    if let Some(o) = map.doc.get("umgebung").and_then(Value::as_object) {
        for (k, v) in o {
            env[k] = v.clone();
        }
    }
    json!({"umgebung": env, "rand": map.doc.get("rand")})
}

fn one_of(key: &str, list: &str, v: &Value) -> Result<(), String> {
    let all = &catalog::get().raw["options"][list];
    let same = |a: &Value| a == v || (a.is_number() && a.as_f64() == v.as_f64());
    if all.as_array().is_some_and(|l| l.iter().any(same)) {
        Ok(())
    } else {
        Err(format!("{key}: one of {all}"))
    }
}

/// Takes over the given values (`uhrzeit`, `tempo`, `wetter`, `jahreszeit`).
pub fn set_environment(map: &mut Map, values: &[(&str, Value)]) -> Result<(), String> {
    let mut env = current(map)["umgebung"].take();
    for (k, v) in values {
        let list = match *k {
            "uhrzeit" => "hours",
            "tempo" => "speeds",
            "wetter" => "weather",
            _ => "seasons",
        };
        one_of(k, list, v)?;
        env[*k] = match v.as_f64() {
            Some(n) => json!(n),
            None => v.clone(),
        };
    }
    let snow = env["wetter"]
        .as_str()
        .is_some_and(|w| w.starts_with("schnee"));
    if snow && env["jahreszeit"] != json!("winter") {
        return Err("snow only falls in winter: set season to winter too".into());
    }
    if env == catalog::get().raw["options"]["defaults"] {
        map.doc.remove("umgebung");
    } else {
        map.doc.insert("umgebung".into(), env);
    }
    Ok(())
}

/// New border `kind` ("" = none) with a strip of `width` m; shapes the terrain.
pub fn set_edge(map: &mut Map, kind: &str, width: f32) -> Result<(), String> {
    if kind.is_empty() {
        map.doc.remove("rand");
        return Ok(());
    }
    let k = Kind::from_name(kind).ok_or("edge: meer, berge, dunst or none")?;
    map.terrain_mut(margin())?;
    let mut t = map.terrain.take().expect("terrain");
    let locked: Vec<u8> = keep_mask(map, &t).iter().map(|k| k & 1).collect();
    let seed = map.doc.get("startwert").and_then(Value::as_f64);
    let f = t.field();
    let seed = seed.unwrap_or(0.0) as i64 as u32;
    shape(&mut t.heights, &f, &locked, k, width, seed);
    map.terrain = Some(t);
    refit_streets(map);
    map.doc.insert(
        "rand".into(),
        json!({"art": kind, "breite": f64::from(width)}),
    );
    Ok(())
}
