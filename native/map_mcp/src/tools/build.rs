//! Street tools: draw a street (polyline), fill a street grid, remove streets.

use super::*;
use crate::catalog;
use crate::geo;
use crate::street_add::{self, Added, NewStreet};
use crate::streets::{self, node_index, polyline};

fn class_names() -> Vec<String> {
    catalog::get()
        .classes
        .iter()
        .map(|c| c.name.clone())
        .collect()
}

pub fn specs() -> Vec<Value> {
    let classes = class_names();
    let cls: Vec<&str> = classes.iter().map(String::as_str).collect();
    vec![
        spec(
            "street_add",
            "Draw a street, path or rail as a polyline. Ends within 4 m of a street join it at its height. Without 'heights' it follows the terrain (embankments/cuts within the class grade limit). A tunnel through a hill: heights 0 at both ends (null inside), or bauart 'tunnel'. Between two points with height 0 the street follows the terrain as far as the grade limit allows: through a steep hill that is a cut or, deeper than 6 m, a tunnel. With 'heights' it runs evenly from one given height to the next; the construction follows by itself: over 3 m above the ground or over water a bridge (over water it must be at least about 4.5 m high), over 6 m below it a tunnel. Crossings with at least 5 m height difference pass over or under, all others become junctions. A bridge over a street: start at 0, go up to 6 or more before it, down to 0 after it, with ramps long enough for the grade limit of the class (6 m at 8 % need about 80-100 m).",
            json!({
                "map": p_map(),
                "points": p_points("Polyline [[x, z], ...], at least 2 points; put a point every 20-50 m on curves."),
                "class": p_enum("Street class (see catalog street_classes; default GRID). Paths: FOOTPATH, GRAVEL, FOREST with kind parkweg.", &cls),
                "kind": p_enum("strasse (default), parkweg (foot/gravel/forest path), gleis (rail).", &["strasse", "parkweg", "gleis"]),
                "name": p_str("German street name (shown in the game)."),
                "name_en": p_str("English street name (optional)."),
                "bauart": p_enum("Default auto. bruecke/tunnel force the whole street (exception, no junctions on the way).", &["auto", "bruecke", "tunnel"]),
                "heights": {"type": "array", "items": {"type": ["number", "null"]}, "description": "One entry per point: height in m above (+) or below (-) the terrain, -16 to 24; 0 = on the ground, null = only a point of the course (e.g. in a curve), the street runs evenly past it."},
            }),
            &["map", "points"],
        ),
        spec(
            "street_grid",
            "Fill a rectangle with a street grid (blocks of 'spacing' m) in one step; all crossings become junctions. Optional rotation around the rectangle centre.",
            json!({
                "map": p_map(),
                "area": p_box("Rectangle in m."),
                "spacing": p_num("Block size in m (30-400, default 100)."),
                "spacing_z": p_num("Block depth in m (default = spacing)."),
                "class": p_enum("Class of the inner streets (default GRID).", &cls),
                "border_class": p_enum("Class of the outer ring (default = class).", &cls),
                "angle": p_num("Rotation in degrees (default 0)."),
                "name": p_str("Name prefix (default 'Straße')."),
            }),
            &["map", "area"],
        ),
        spec(
            "street_remove",
            "Remove streets by segment id, or every segment passing within 'radius' of (x, z). Unused nodes go too.",
            json!({"map": p_map(), "segments": {"type": "array", "items": {"type": "integer"}},
                "x": p_num("x"), "z": p_num("z"), "radius": p_num("m (default 5)")}),
            &["map"],
        ),
    ]
}

pub fn call(s: &mut Session, name: &str, a: &Value) -> Option<Out> {
    Some(match name {
        "street_add" => add(s, a),
        "street_grid" => grid(s, a),
        "street_remove" => remove(s, a),
        _ => return None,
    })
}

pub fn street(a: &Value, pts: Vec<P>, class: &str, name: String) -> Result<NewStreet, String> {
    let kind = s_or(a, "kind", "strasse").to_string();
    if !matches!(kind.as_str(), "strasse" | "parkweg" | "gleis") {
        return Err(format!("kind {kind}: strasse, parkweg or gleis"));
    }
    let class = if kind == "parkweg" && class == "GRID" {
        "FOOTPATH"
    } else {
        class
    };
    if kind != "gleis" && catalog::get().class(class).is_none() {
        return Err(format!(
            "unknown street class {class}; see catalog street_classes"
        ));
    }
    let bauart = match s_or(a, "bauart", "auto") {
        "auto" => None,
        b @ ("bruecke" | "tunnel") => Some(b.to_string()),
        b => return Err(format!("bauart {b}: auto, bruecke or tunnel")),
    };
    let rel = heights(a, pts.len())?;
    if name.chars().count() > 200 {
        return Err("name: at most 200 characters".into());
    }
    let name_en = s_or(a, "name_en", "").trim().to_string();
    if name_en.chars().count() > 200 {
        return Err("name_en: at most 200 characters".into());
    }
    Ok(NewStreet {
        pts,
        class: class.into(),
        kind,
        name,
        name_en,
        bauart,
        rel,
    })
}

/// `heights`: one entry per point within the range of the editor's height control.
fn heights(a: &Value, n: usize) -> Result<Vec<Option<f32>>, String> {
    let Some(list) = a.get("heights").filter(|v| !v.is_null()) else {
        return Ok(Vec::new());
    };
    let list = list
        .as_array()
        .filter(|l| l.len() == n)
        .ok_or("heights: one entry per point")?;
    let lim = |k: &str, d: f32| catalog::get().num(&["street_heights", k], d);
    let (lo, hi) = (lim("min_offset", -16.0), lim("max_offset", 24.0));
    list.iter()
        .map(|v| match v.as_f64() {
            _ if v.is_null() => Ok(None),
            Some(h) if (lo..=hi).contains(&(h as f32)) => Ok(Some(h as f32)),
            _ => Err(format!(
                "heights: numbers from {lo} to {hi} (m above the terrain) or null"
            )),
        })
        .collect()
}

pub fn added(r: &Added) -> Value {
    let m = |v: f32| f64::from(v).round();
    json!({"segments": r.segments, "new_nodes": r.nodes, "junctions": r.junctions,
        "passes_over_or_under": r.over,
        "steepest_percent": (f64::from(r.grade) * 1000.0).round() / 10.0,
        "length_m": {"ground": m(r.kinds[0]), "embankment_or_cut": m(r.kinds[1]),
            "bridge": m(r.kinds[2]), "tunnel": m(r.kinds[3])},
        "warnings": r.warnings})
}

fn add(s: &mut Session, a: &Value) -> Out {
    let id = id_arg(a)?.to_string();
    let st = street(
        a,
        points(a, "points", 2)?,
        s_or(a, "class", "GRID"),
        s_or(a, "name", "").into(),
    )?;
    let r = s.edit(&id, |m| street_add::add(m, &st))?;
    text(added(&r))
}

fn grid(s: &mut Session, a: &Value) -> Out {
    let id = id_arg(a)?.to_string();
    let b = area(a, "area")?.ok_or("area missing")?;
    let sx = f_or(a, "spacing", 100.0)?.clamp(30.0, 400.0);
    let sz = f_or(a, "spacing_z", sx)?.clamp(30.0, 400.0);
    let class = s_or(a, "class", "GRID").to_string();
    let border = s_or(a, "border_class", &class).to_string();
    let prefix = s_or(a, "name", "Straße").to_string();
    let (sin, cos) = f_or(a, "angle", 0.0)?.to_radians().sin_cos();
    let c = [(b[0] + b[2]) * 0.5, (b[1] + b[3]) * 0.5];
    let rot = |p: P| {
        let (dx, dz) = (p[0] - c[0], p[1] - c[1]);
        [c[0] + dx * cos - dz * sin, c[1] + dx * sin + dz * cos]
    };
    let nx = ((b[2] - b[0]) / sx).round().max(1.0) as usize;
    let nz = ((b[3] - b[1]) / sz).round().max(1.0) as usize;
    let (stepx, stepz) = ((b[2] - b[0]) / nx as f32, (b[3] - b[1]) / nz as f32);
    let mut lines = Vec::new();
    for i in 0..=nz {
        let z = b[1] + i as f32 * stepz;
        let cl = if i == 0 || i == nz { &border } else { &class };
        lines.push((
            vec![rot([b[0], z]), rot([b[2], z])],
            cl.clone(),
            format!("{prefix} {}", i + 1),
        ));
    }
    for i in 0..=nx {
        let x = b[0] + i as f32 * stepx;
        let cl = if i == 0 || i == nx { &border } else { &class };
        lines.push((
            vec![rot([x, b[1]]), rot([x, b[3]])],
            cl.clone(),
            format!("{prefix} {}", (b'A' + (i % 26) as u8) as char),
        ));
    }
    let mut specs = Vec::new();
    for (pts, cl, name) in lines {
        specs.push(street(a, pts, &cl, name)?);
    }
    let r = s.edit(&id, |m| {
        let mut n = (0, 0);
        for st in &specs {
            let r = street_add::add(m, st)?;
            n.0 += r.segments.len();
            n.1 += r.junctions;
        }
        Ok(n)
    })?;
    text(json!({"segments": r.0, "junctions": r.1, "blocks": nx * nz}))
}

fn remove(s: &mut Session, a: &Value) -> Out {
    let id = id_arg(a)?.to_string();
    let mut ids: Vec<i64> = a
        .get("segments")
        .and_then(Value::as_array)
        .map(|v| v.iter().filter_map(Value::as_i64).collect())
        .unwrap_or_default();
    let near = match (a.get("x"), a.get("z")) {
        (Some(_), Some(_)) => Some(([f(a, "x")?, f(a, "z")?], f_or(a, "radius", 5.0)?)),
        _ => None,
    };
    if ids.is_empty() && near.is_none() {
        return Err("give segments or x/z".into());
    }
    let n = s.edit(&id, |m| {
        if let Some((p, r)) = near {
            let nodes = node_index(m);
            for seg in m.list("segmente") {
                let line = polyline(seg, &nodes);
                if line
                    .windows(2)
                    .any(|w| geo::dist(geo::closest(p, w[0], w[1]).0, p) <= r)
                {
                    ids.extend(streets::id(seg));
                }
            }
        }
        Ok(streets::remove(m, &ids))
    })?;
    text(json!({"removed_segments": n}))
}
