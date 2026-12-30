//! Tools for stops, player starts, zones and special places.

use super::*;
use crate::catalog;
use crate::geo;
use crate::ship;
use crate::streets::{node_index, num, polyline, r2};

/// How far from a street a stop may be asked for, and the least distance of two (`StopTool`).
const STOP_REACH: f32 = 30.0;
const STOP_GAP: f32 = 8.0;

pub fn specs() -> Vec<Value> {
    let cat = catalog::get();
    let zones = cat.list_of(&["zones"]);
    let zones: Vec<&str> = zones.iter().map(String::as_str).collect();
    vec![
        spec(
            "stop_add",
            "Mark a taxi stand or bus stop on the nearest street (within 30 m) at the kerb on the side of (x, z).",
            json!({"map": p_map(), "art": p_enum("Kind.", &["taxi", "bus"]), "x": p_num("x"), "z": p_num("z")}),
            &["map", "art", "x", "z"],
        ),
        spec(
            "player_start_set",
            "Set the main player start on the nearest street to (x, z) (direction = street direction; 'rot' in the answer: 0 looks to +z, 90 to +x), or add a further start (extra=true, mode auto/fuss, on foot anywhere).",
            json!({"map": p_map(), "x": p_num("x"), "z": p_num("z"), "extra": {"type": "boolean"},
                "mode": p_enum("auto = by car (default), fuss = on foot.", &["auto", "fuss"]), "name": p_str("Optional label.")}),
            &["map", "x", "z"],
        ),
        spec(
            "zone_add",
            "Add a zone (district name, kind, storeys, density) as polygon; the editor's district filler and the labels use it.",
            json!({"map": p_map(), "polygon": p_points("Zone [[x, z], ...], 3+ points."), "art": p_enum("Kind.", &zones),
                "name": p_str("District name."), "stil": p_str("Catalog district style, e.g. ALTSTADT (default: by kind)."),
                "floors_min": {"type": "integer"}, "floors_max": {"type": "integer"}, "density": p_num("0-1 (default 1).")}),
            &["map", "polygon", "art"],
        ),
        spec(
            "place_add",
            "Add a special place: a point (mission, laden, tankstelle, aussicht, or the boat berth liegeplatz in water at least 0.6 m deep, with direction) or an area (parkplatz with direction, sperrzone).",
            json!({"map": p_map(), "art": p_str("Kind, see catalog places."), "name": p_str("Label."), "x": p_num("Point x."), "z": p_num("Point z."),
                "polygon": p_points("Area kinds: polygon."), "direction": p_num("parkplatz: parking direction, liegeplatz: bow direction, in degrees (0 = south, 90 = east).")}),
            &["map", "art"],
        ),
        spec(
            "party_ship_moor",
            "Moor the party ship (a club to walk on) with its pier. (x, z) = edge of the bank; without rot the nearest bank within 40 m with enough open water (about 30 m along and 22 m out) is taken. Change or remove it with items_change / items_remove, category props.",
            json!({"map": p_map(), "x": p_num("x"), "z": p_num("z"),
                "rot": p_num("Degrees: 0 = the pier runs out to -z, 90 = to -x, 180 = to +z, 270 = to +x. Then (x, z) is taken exactly.")}),
            &["map", "x", "z"],
        ),
    ]
}

pub fn call(s: &mut Session, name: &str, a: &Value) -> Option<Out> {
    Some(match name {
        "stop_add" => edit(s, a, &|m| stop(m, a)),
        "player_start_set" => edit(s, a, &|m| start(m, a)),
        "zone_add" => edit(s, a, &|m| zone(m, a)),
        "place_add" => edit(s, a, &|m| place_add(m, a)),
        "party_ship_moor" => edit(s, a, &|m| {
            let rot = a.get("rot").filter(|r| !r.is_null());
            let rot = rot.map(|_| f(a, "rot")).transpose()?;
            ship::moor(m, [f(a, "x")?, f(a, "z")?], rot)
        }),
        _ => return None,
    })
}

/// Nearest point on a drivable ground street (no tunnel) and its direction, like
/// `MapGeometry.nearest_street`.
fn nearest_street(m: &Map, p: P) -> Option<(P, P, f32)> {
    let nodes = node_index(m);
    let mut best: Option<(P, P, f32)> = None;
    for seg in m.list("segmente") {
        if seg.get("kind").and_then(Value::as_str) != Some("strasse")
            || seg.get("bauart").and_then(Value::as_str) == Some("tunnel")
        {
            continue;
        }
        for w in polyline(seg, &nodes).windows(2) {
            let (q, _) = geo::closest(p, w[0], w[1]);
            let d = geo::dist(q, p);
            let l = geo::dist(w[0], w[1]);
            if l > 0.01 && best.is_none_or(|b| d < b.2) {
                best = Some((q, [(w[1][0] - w[0][0]) / l, (w[1][1] - w[0][1]) / l], d));
            }
        }
    }
    best
}

fn stop(m: &mut Map, a: &Value) -> Result<Value, String> {
    let p = [f(a, "x")?, f(a, "z")?];
    let art = s(a, "art")?;
    if !catalog::get().list_of(&["stops"]).iter().any(|k| k == art) {
        return Err("art: taxi or bus".into());
    }
    let (on, rot) = kerb(m, p)?;
    let taken = |h: &Value| geo::dist([num(h, "x"), num(h, "z")], on) < STOP_GAP;
    if m.list("haltepunkte").iter().any(taken) {
        return Err("there is already a stop within 8 m".into());
    }
    m.list_mut("haltepunkte")
        .push(json!({"art": art, "x": r2(on[0]), "z": r2(on[1]), "rot": rot}));
    Ok(json!({"x": r2(on[0]), "z": r2(on[1]), "rot": rot}))
}

/// Place on the nearest street and driving direction whose right-hand kerb is on the side of `p`.
fn kerb(m: &Map, p: P) -> Result<(P, f32), String> {
    let (on, dir, d) = nearest_street(m, p).ok_or("no street on the map")?;
    if d > STOP_REACH {
        return Err(format!("no street within 30 m (nearest {d:.1} m)"));
    }
    let right = [-dir[1], dir[0]];
    let dd = if (p[0] - on[0]) * right[0] + (p[1] - on[1]) * right[1] >= 0.0 {
        dir
    } else {
        [-dir[0], -dir[1]]
    };
    Ok((on, (dd[0].atan2(dd[1]).to_degrees() * 10.0).round() / 10.0))
}

/// Puts moved or retyped stops back to the kerb (`items_change`).
pub fn settle_stops(m: &mut Map, ids: &[usize], a: &Value) -> Result<(), String> {
    let moved = ["to_x", "to_z", "dx", "dz"]
        .iter()
        .any(|k| a.get(*k).is_some());
    let art = a.get("art").and_then(Value::as_str);
    if art.is_some_and(|k| !catalog::get().list_of(&["stops"]).iter().any(|s| s == k)) {
        return Err("art: taxi or bus".into());
    }
    for i in ids {
        let h = &m.list("haltepunkte")[*i];
        let p = [num(h, "x"), num(h, "z")];
        if moved {
            let (on, rot) = kerb(m, p)?;
            let h = &mut m.list_mut("haltepunkte")[*i];
            (h["x"], h["z"], h["rot"]) = (json!(r2(on[0])), json!(r2(on[1])), json!(rot));
        }
        if let Some(k) = art {
            m.list_mut("haltepunkte")[*i]["art"] = json!(k);
        }
    }
    Ok(())
}

fn start(m: &mut Map, a: &Value) -> Result<Value, String> {
    let p = [f(a, "x")?, f(a, "z")?];
    let mode = s_or(a, "mode", "auto");
    let extra = b_or(a, "extra", false);
    let (pos, rot) = match nearest_street(m, p) {
        Some((q, d, dist)) if dist <= 40.0 => (q, d[0].atan2(d[1]).to_degrees()),
        _ if mode == "fuss" => (p, 0.0),
        _ => return Err("by car the start must lie within 40 m of a street".into()),
    };
    let mut e = json!({"x": r2(pos[0]), "z": r2(pos[1]), "rot": r2(rot)});
    if mode == "fuss" {
        e["modus"] = json!("fuss");
    }
    if let Some(n) = a
        .get("name")
        .and_then(Value::as_str)
        .filter(|n| !n.is_empty())
    {
        e["name"] = json!(n.chars().take(200).collect::<String>());
    }
    if extra {
        if m.list("starts").len() + 1 >= 64 {
            return Err("at most 64 starts".into());
        }
        m.list_mut("starts").push(e.clone());
    } else {
        e["gesetzt"] = json!(true);
        m.doc.insert("spieler_start".into(), e.clone());
    }
    Ok(e)
}

fn zone(m: &mut Map, a: &Value) -> Result<Value, String> {
    let art = s(a, "art")?;
    if !catalog::get().list_of(&["zones"]).iter().any(|k| k == art) {
        return Err(format!("unknown zone kind {art}"));
    }
    let pts: Vec<Value> = points(a, "polygon", 3)?
        .iter()
        .map(|p| json!([r2(p[0]), r2(p[1])]))
        .collect();
    let lo = a
        .get("floors_min")
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .clamp(0, 60);
    let hi = a
        .get("floors_max")
        .and_then(Value::as_i64)
        .unwrap_or(60)
        .clamp(lo, 60);
    m.list_mut("zonen").push(json!({"art": art, "name": s_or(a, "name", ""), "stil": s_or(a, "stil", ""),
        "geschosse": [lo as f64, hi as f64], "dichte": f_or(a, "density", 1.0)?.clamp(0.0, 1.0), "punkte": pts}));
    Ok(json!({"zones": m.list("zonen").len()}))
}

fn place_add(m: &mut Map, a: &Value) -> Result<Value, String> {
    let cat = catalog::get();
    let art = s(a, "art")?;
    let name = s_or(a, "name", "");
    let e = if cat.list_of(&["places", "areas"]).iter().any(|k| k == art) {
        let pts: Vec<Value> = points(a, "polygon", 3)?
            .iter()
            .map(|p| json!([r2(p[0]), r2(p[1])]))
            .collect();
        let mut e = json!({"art": art, "name": name, "punkte": pts});
        if art == "parkplatz" {
            e["richtung"] = json!(r2(f_or(a, "direction", 0.0)?));
        }
        e
    } else if cat.list_of(&["places", "points"]).iter().any(|k| k == art) {
        let mut e = json!({"art": art, "name": name, "x": r2(f(a, "x")?), "z": r2(f(a, "z")?)});
        if art == "liegeplatz" {
            e["richtung"] = json!(r2(f_or(a, "direction", 0.0)?));
        }
        e
    } else {
        return Err(format!("unknown place kind {art}; see catalog places"));
    };
    m.list_mut("orte").push(e);
    Ok(json!({"places": m.list("orte").len()}))
}
