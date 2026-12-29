//! Curve tool: a street with an exact arc instead of a chain of points.

use super::*;
use crate::catalog;
use crate::street_curve::{self, Curve};

pub fn specs() -> Vec<Value> {
    let cls: Vec<&str> = catalog::get()
        .classes
        .iter()
        .map(|c| c.name.as_str())
        .collect();
    vec![spec(
        "street_curve",
        "Build one smooth curve with an exact arc, like the editor's curve tool; better than many points in street_add. With 'corner': straight from 'from' towards the corner, a rounded bend, straight on to 'to'. Without 'corner': 'from' is the open end of a street and the curve continues it without a kink to 'to'. Ends within 4 m of a street join it. Refused when the bend is tighter than the class allows. Chain calls for S-curves and serpentines. 'exact' in the answer is false when junctions split the curve; it then keeps closely spaced points.",
        json!({
            "map": p_map(),
            "from": p_point("Start [x, z]."),
            "corner": p_point("Where the two straights would meet [x, z]."),
            "to": p_point("End [x, z]."),
            "max_radius": p_num("Largest radius in m (only with corner; default: as wide as fits)."),
            "class": p_enum("Street class (default GRID); path classes with kind parkweg.", &cls),
            "kind": p_enum("strasse (default) or parkweg.", &["strasse", "parkweg"]),
            "name": p_str("German street name."),
            "name_en": p_str("English street name (optional)."),
            "bauart": p_enum("Default auto.", &["auto", "bruecke", "tunnel"]),
            "heights": {"type": "array", "items": {"type": ["number", "null"]}, "minItems": 2, "maxItems": 2, "description": "Height in m above the terrain at start and end, as in street_add; the curve climbs evenly between them."},
        }),
        &["map", "from", "to"],
    )]
}

fn p_point(d: &str) -> Value {
    json!({"type": "array", "description": d, "items": {"type": "number"}, "minItems": 2, "maxItems": 2})
}

pub fn call(s: &mut Session, name: &str, a: &Value) -> Option<Out> {
    (name == "street_curve").then(|| edit(s, a, &|m| curve(m, a)))
}

fn point(a: &Value, k: &str) -> Result<P, String> {
    let n = |i: usize| a.get(k).and_then(|p| p.get(i)).and_then(Value::as_f64);
    match (n(0), n(1)) {
        (Some(x), Some(z)) => Ok([finite(x as f32, k)?, finite(z as f32, k)?]),
        _ => Err(format!("{k}: point [x, z] expected")),
    }
}

fn curve(m: &mut Map, a: &Value) -> Result<Value, String> {
    if s_or(a, "kind", "strasse") == "gleis" {
        return Err("kind: strasse or parkweg".into());
    }
    let corner = a.get("corner").filter(|v| !v.is_null());
    let c = Curve {
        from: point(a, "from")?,
        corner: corner.map(|_| point(a, "corner")).transpose()?,
        to: point(a, "to")?,
        r_max: f_or(a, "max_radius", 0.0)?.max(0.0),
    };
    // Class, kind, name and the two heights follow the rules of street_add.
    let st = build::street(
        a,
        vec![c.from, c.to],
        s_or(a, "class", "GRID"),
        s_or(a, "name", "").into(),
    )?;
    let need = catalog::get()
        .class(&st.class)
        .map_or(0.0, street_curve::min_radius);
    let (r, radius, exact) = street_curve::add(m, &c, st, need)?;
    let mut out = build::added(&r);
    out["radius_m"] = if radius.is_finite() {
        json!((radius * 10.0).round() / 10.0)
    } else {
        json!("straight")
    };
    out["exact"] = json!(exact);
    Ok(out)
}
