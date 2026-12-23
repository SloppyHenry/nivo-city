//! Changing placed things in place: houses, plants, green areas, stops, zones, places and
//! starts keep their entry, only the given fields change.

use crate::catalog::{self, valid_key};
use crate::geo::{self, P};
use crate::house_spot::Spots;
use crate::map::Map;
use crate::streets::{num, r2};
use crate::tools::{f, f_or, points, s};
use serde_json::{Value, json};

/// The list of category `c`.
pub fn list_mut<'a>(m: &'a mut Map, c: &str) -> Result<&'a mut Vec<Value>, String> {
    Ok(match c {
        "houses" => m.sub_mut("gebaeude", "gesetzt"),
        "plants" => m.sub_mut("gruen", "objekte"),
        "green_areas" => m.sub_mut("gruen", "flaechen"),
        "stops" => m.list_mut("haltepunkte"),
        "zones" => m.list_mut("zonen"),
        "places" => m.list_mut("orte"),
        "starts" => m.list_mut("starts"),
        "props" => m.list_mut("props"),
        c => return Err(format!("unknown category {c}")),
    })
}

/// Middle of an area or the point of an entry.
pub fn spot(v: &Value) -> P {
    let pts = crate::pack::poly(v.get("punkte").or(v.get("points")));
    if pts.is_empty() {
        return [num(v, "x"), num(v, "z")];
    }
    let n = pts.len() as f32;
    [
        pts.iter().map(|p| p[0]).sum::<f32>() / n,
        pts.iter().map(|p| p[1]).sum::<f32>() / n,
    ]
}

/// Changes the entries `hit` accepts (index, middle); `a` holds the new values. Also returns their
/// indices.
pub fn change(
    m: &mut Map,
    category: &str,
    a: &Value,
    hit: &dyn Fn(usize, P) -> bool,
) -> Result<(Value, Vec<usize>), String> {
    let list = list_mut(m, category)?;
    let mut done = Vec::new();
    for (i, v) in list.iter_mut().enumerate() {
        if hit(i, spot(v)) {
            one(category, v, a)?;
            done.push(i);
        }
    }
    if done.is_empty() {
        return Err("nothing there; map_region lists indices and positions".into());
    }
    let mut out = json!({"changed": done.len()});
    if category == "houses" {
        let bad = Spots::of(m).report(m, done.iter().copied());
        if !bad.is_empty() {
            out["warning"] = json!("some houses stand badly, see problems");
            out["problems"] = json!(bad);
        }
    }
    if category == "props" {
        let bad = crate::ship::report(m, &done);
        if !bad.is_empty() {
            out["warning"] = json!("the ship cannot lie there, see problems");
            out["problems"] = json!(bad);
        }
    }
    Ok((out, done))
}

fn one(category: &str, v: &mut Value, a: &Value) -> Result<(), String> {
    let has = |k: &str| a.get(k).is_some_and(|x| !x.is_null());
    if has("key") {
        set_key(category, v, s(a, "key")?)?;
    }
    move_by(v, a)?;
    if has("polygon") {
        let to = if category == "green_areas" {
            "points"
        } else {
            "punkte"
        };
        if v.get(to).is_none() {
            return Err("this entry is a point, not an area".into());
        }
        let pts = points(a, "polygon", 3)?;
        v[to] = pts.iter().map(|p| json!([r2(p[0]), r2(p[1])])).collect();
    }
    if has("name") {
        if !matches!(category, "zones" | "places" | "starts") {
            return Err(format!("{category} have no name"));
        }
        v["name"] = json!(s(a, "name")?.chars().take(200).collect::<String>());
    }
    if has("scale") && category == "plants" {
        v["scale"] = json!(f(a, "scale")?.clamp(0.2, 4.0));
    }
    match category {
        "zones" => zone(v, a),
        "places" => place(v, a),
        "starts" if has("mode") => {
            if s(a, "mode")? == "fuss" {
                v["modus"] = json!("fuss");
            } else if let Some(o) = v.as_object_mut() {
                o.remove("modus");
            }
            Ok(())
        }
        _ => Ok(()),
    }
}

fn set_key(category: &str, v: &mut Value, key: &str) -> Result<(), String> {
    let cat = catalog::get();
    let known = match category {
        "houses" => cat.building_rect(key).is_some(),
        "plants" => cat.has_plant(key),
        _ => return Err(format!("{category} have no model key")),
    };
    if !known || !valid_key(key) {
        return Err(format!("unknown model {key}; see catalog"));
    }
    v["key"] = json!(key);
    Ok(())
}

/// `x`/`z` (new middle), `dx`/`dz` (shift), `rot` (new angle), `turn` (added angle).
fn move_by(v: &mut Value, a: &Value) -> Result<(), String> {
    let at = spot(v);
    let to = [
        f_or(a, "to_x", at[0])? + f_or(a, "dx", 0.0)?,
        f_or(a, "to_z", at[1])? + f_or(a, "dz", 0.0)?,
    ];
    let d = [to[0] - at[0], to[1] - at[1]];
    if d != [0.0, 0.0] {
        if v.get("x").is_some() {
            (v["x"], v["z"]) = (json!(r2(to[0])), json!(r2(to[1])));
        }
        for k in ["punkte", "points"] {
            for p in v
                .get_mut(k)
                .and_then(Value::as_array_mut)
                .into_iter()
                .flatten()
            {
                let g = |i: usize| p[i].as_f64().unwrap_or(0.0) as f32;
                *p = json!([r2(g(0) + d[0]), r2(g(1) + d[1])]);
            }
        }
    }
    let old = num(v, "rot");
    let rot = f_or(a, "rot", old)? + f_or(a, "turn", 0.0)?;
    if rot != old {
        if v.get("x").is_none() {
            return Err("areas have no rotation".into());
        }
        v["rot"] = json!(r2(rot.rem_euclid(360.0)));
    }
    Ok(())
}

fn zone(v: &mut Value, a: &Value) -> Result<(), String> {
    if let Some(art) = a.get("art").and_then(Value::as_str) {
        if !catalog::get().list_of(&["zones"]).iter().any(|k| k == art) {
            return Err(format!("unknown zone kind {art}"));
        }
        v["art"] = json!(art);
    }
    if let Some(st) = a.get("stil").and_then(Value::as_str) {
        v["stil"] = json!(st);
    }
    if a.get("density").is_some() {
        v["dichte"] = json!(f(a, "density")?.clamp(0.0, 1.0));
    }
    let old = |i: usize, d: f64| v["geschosse"][i].as_f64().unwrap_or(d) as f32;
    let lo = f_or(a, "floors_min", old(0, 0.0))?.clamp(0.0, 60.0).round();
    let hi = f_or(a, "floors_max", old(1, 60.0))?.clamp(lo, 60.0).round();
    if a.get("floors_min").is_some() || a.get("floors_max").is_some() {
        v["geschosse"] = json!([f64::from(lo), f64::from(hi)]);
    }
    Ok(())
}

fn place(v: &mut Value, a: &Value) -> Result<(), String> {
    if let Some(art) = a.get("art").and_then(Value::as_str) {
        let group = if v.get("punkte").is_some() {
            "areas"
        } else {
            "points"
        };
        let all = catalog::get().list_of(&["places", group]);
        if !all.iter().any(|k| k == art) {
            return Err(format!(
                "kind must stay one of the {group}: {}",
                all.join(", ")
            ));
        }
        v["art"] = json!(art);
    }
    if a.get("direction").is_some() {
        if v["art"] != json!("parkplatz") && v.get("richtung").is_none() {
            return Err("this kind of place has no direction".into());
        }
        v["richtung"] = json!(r2(f(a, "direction")?));
    }
    Ok(())
}

/// Makes further start `i` the main start; the old main start takes its place.
pub fn main_start(m: &mut Map, i: usize) -> Result<Value, String> {
    let mut e = m.list("starts").get(i).cloned().ok_or("no such start")?;
    e["gesetzt"] = json!(true);
    let old = m.doc.insert("spieler_start".into(), e.clone());
    let set = |o: &Value| o.get("gesetzt").and_then(Value::as_bool) == Some(true);
    match old.filter(set) {
        Some(mut o) => {
            o.as_object_mut().map(|o| o.remove("gesetzt"));
            m.list_mut("starts")[i] = o;
        }
        None => {
            m.list_mut("starts").remove(i);
        }
    }
    Ok(e)
}

/// Selection by `index`, `indices`, `x`/`z`/`radius`, `area` or `all`.
pub type Hit = Box<dyn Fn(usize, P) -> bool>;

pub fn selection(a: &Value) -> Result<Hit, String> {
    let mut idx: Vec<usize> = a
        .get("indices")
        .and_then(Value::as_array)
        .map(|v| {
            v.iter()
                .filter_map(Value::as_u64)
                .map(|i| i as usize)
                .collect()
        })
        .unwrap_or_default();
    idx.extend(a.get("index").and_then(Value::as_u64).map(|i| i as usize));
    let all = a.get("all").and_then(Value::as_bool).unwrap_or(false);
    let b = crate::tools::area(a, "area")?;
    let near = match (a.get("x"), a.get("z")) {
        (Some(_), Some(_)) => Some(([f(a, "x")?, f(a, "z")?], f_or(a, "radius", 5.0)?)),
        _ => None,
    };
    if !all && idx.is_empty() && b.is_none() && near.is_none() {
        return Err("give index, x/z, area or all".into());
    }
    Ok(Box::new(move |i, p| {
        all || idx.contains(&i)
            || b.is_some_and(|b| p[0] >= b[0] && p[0] <= b[2] && p[1] >= b[1] && p[1] <= b[3])
            || near.is_some_and(|(q, r)| geo::dist(p, q) <= r)
    }))
}
