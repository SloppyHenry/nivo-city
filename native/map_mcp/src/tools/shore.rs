//! Tools for water structures: shore walls, quays, harbour basins, dams, waterfalls.

use super::*;
use crate::shore;

pub fn specs() -> Vec<Value> {
    vec![
        spec(
            "shore_wall",
            "Build a shore wall or quay along a line at the edge of water. The land side (the higher side) becomes flat at the top of the wall, the water side is dredged.",
            json!({"map": p_map(), "points": p_points("Line along the shore [[x, z], ...]."),
                "kind": p_enum("mauer = shore wall, kai = quay with bollards.", &["mauer", "kai"]),
                "height": p_num("Top above the water in m (0.5-12, default 2).")}),
            &["map", "points", "kind"],
        ),
        spec(
            "harbour_basin",
            "Dig a harbour basin with quays. At least one edge of the polygon must touch water; those edges stay open as the mouth.",
            json!({"map": p_map(), "polygon": p_points("Basin [[x, z], ...], 3+ points."),
                "height": p_num("Quay above the water in m (0.5-12, default 2)."), "depth": p_num("Depth in m (1-20, default 4).")}),
            &["map", "polygon"],
        ),
        spec(
            "dam",
            "Build a dam across a valley between two points; the valley behind it fills with water.",
            json!({"map": p_map(), "points": p_points("Exactly two points on the slopes on both sides."),
                "rise": p_num("Water above the lowest ground of the line in m (2-60, default 12)."),
                "road": {"type": "boolean", "description": "Road on the crest (default false)."}}),
            &["map", "points"],
        ),
        spec(
            "waterfall",
            "Set a waterfall into the river near (x, z): the water level drops there at once.",
            json!({"map": p_map(), "x": p_num("x"), "z": p_num("z"), "height": p_num("Drop in m (0.5-40, default 4).")}),
            &["map", "x", "z"],
        ),
        spec(
            "water_remove",
            "Remove rivers, lakes, shore walls, quays, basins and dams that come within 'radius' of (x, z).",
            json!({"map": p_map(), "x": p_num("x"), "z": p_num("z"), "radius": p_num("m (default 20)")}),
            &["map", "x", "z"],
        ),
    ]
}

pub fn call(s: &mut Session, name: &str, a: &Value) -> Option<Out> {
    Some(match name {
        "shore_wall" => edit(s, a, &|m| {
            let kind = super::s(a, "kind")?;
            if !matches!(kind, "mauer" | "kai") {
                return Err("kind: mauer or kai".into());
            }
            let pts = points(a, "points", 2).and_then(few)?;
            shore::wall(m, kind, &pts, height(a)?)
        }),
        "harbour_basin" => edit(s, a, &|m| {
            let pts = points(a, "polygon", 3).and_then(few)?;
            let depth = f_or(a, "depth", 4.0)?.clamp(1.0, 20.0);
            shore::basin(m, &pts, height(a)?, depth)
        }),
        "dam" => edit(s, a, &|m| {
            let pts = points(a, "points", 2)?;
            if pts.len() != 2 || crate::geo::dist(pts[0], pts[1]) < 8.0 {
                return Err("points: exactly two, at least 8 m apart".into());
            }
            let rise = f_or(a, "rise", 12.0)?.clamp(2.0, 60.0);
            shore::dam(m, pts[0], pts[1], rise, b_or(a, "road", false))
        }),
        "waterfall" => edit(s, a, &|m| {
            let h = f_or(a, "height", 4.0)?.clamp(0.5, 40.0);
            shore::waterfall(m, [f(a, "x")?, f(a, "z")?], h)
        }),
        "water_remove" => edit(s, a, &|m| {
            let r = f_or(a, "radius", 20.0)?.clamp(0.0, 2000.0);
            Ok(json!({"ok": true, "removed": shore::remove(m, [f(a, "x")?, f(a, "z")?], r)}))
        }),
        _ => return None,
    })
}

fn height(a: &Value) -> Result<f32, String> {
    Ok(f_or(a, "height", 2.0)?.clamp(0.5, 12.0))
}

/// Points of one structure (`WaterWorks.MAX_POINTS`).
fn few(p: Vec<P>) -> Result<Vec<P>, String> {
    if p.len() > 500 {
        return Err("at most 500 points".into());
    }
    Ok(p)
}
