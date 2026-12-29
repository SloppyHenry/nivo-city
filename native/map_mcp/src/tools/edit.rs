//! Tools that change what is already there instead of removing and placing it again.

use super::items::CATEGORIES;
use super::*;
use crate::change;
use crate::geo;
use crate::street_edit::{self, Change};
use crate::street_round;
use crate::streets::{id, node_index, num, polyline, r2};

pub fn specs() -> Vec<Value> {
    let cat = crate::catalog::get();
    let cls: Vec<&str> = cat.classes.iter().map(|c| c.name.as_str()).collect();
    vec![
        spec(
            "street_change",
            "Change class, name, construction or tunnel portals of streets that exist (segment ids from street_network or map_region, or every segment within 'radius' of x/z). The course stays.",
            json!({"map": p_map(), "segments": {"type": "array", "items": {"type": "integer"}},
                "x": p_num("x"), "z": p_num("z"), "radius": p_num("m (default 5)"),
                "class": p_enum("New street class; path classes turn it into a path.", &cls),
                "name": p_str("New German name (empty = none)."),
                "name_en": p_str("New English name (empty = none)."),
                "bauart": p_enum("auto = back to automatic.", &["auto", "bruecke", "tunnel"]),
                "portal": p_enum("Look of the tunnel portals: beton (concrete), naturstein (natural stone), auto = by hill height. Only seen where the street is a tunnel.", &["auto", "beton", "naturstein"])}),
            &["map"],
        ),
        spec(
            "street_node_move",
            "Move a junction or street end (node id, or the node nearest to x/z within 15 m); all streets there follow. Inner curve points are no nodes. Within 4 m of another node or street it joins it.",
            json!({"map": p_map(), "node": {"type": "integer"}, "x": p_num("Instead of node."), "z": p_num("Instead of node."),
                "to_x": p_num("New x."), "to_z": p_num("New z."), "join": {"type": "boolean", "description": "Default true."}}),
            &["map", "to_x", "to_z"],
        ),
        spec(
            "roundabout_add",
            "Turn a junction into a roundabout: the streets end at the rim and traffic circles one way. Needs at least two streets on the ground and no houses inside. Build it before filling districts with houses. Draw all streets through the junction first; 'arms' in the answer counts the joined ones. Traffic lights need no tool: the game puts them on larger junctions by itself.",
            json!({"map": p_map(), "x": p_num("Centre x."), "z": p_num("Centre z."), "radius": p_num("m (12-24, default 16)."), "name": p_str("Name of the square.")}),
            &["map", "x", "z"],
        ),
        spec(
            "roundabout_remove",
            "Remove the roundabout or square at (x, z). The streets then end at its old rim; connect them with street_add.",
            json!({"map": p_map(), "x": p_num("x"), "z": p_num("z"), "radius": p_num("m (default 5)")}),
            &["map", "x", "z"],
        ),
        spec(
            "items_change",
            "Change placed things without removing them: move (to_x/to_z or dx/dz), turn, swap the model, rename, reshape an area, change a zone's kind, style, storeys or density, a parking lot's direction, a start's mode. Choose by index (map_region), x/z/radius, area or all; only given fields change.",
            json!({"map": p_map(), "category": p_enum("What.", &CATEGORIES),
                "index": {"type": "integer"}, "indices": {"type": "array", "items": {"type": "integer"}},
                "x": p_num("Choose by place."), "z": p_num("Choose by place."), "radius": p_num("m (default 5)."),
                "area": p_box("Choose by box."), "all": {"type": "boolean"},
                "to_x": p_num("New x (areas: of the middle)."), "to_z": p_num("New z."), "dx": p_num("Shift in x."), "dz": p_num("Shift in z."),
                "rot": p_num("New rotation in degrees."), "turn": p_num("Turn by degrees."),
                "key": p_str("houses, plants: new model."), "scale": p_num("plants: 0.2-4."),
                "name": p_str("zones, places, starts."), "polygon": p_points("zones, green_areas, places: new outline."),
                "art": p_str("zones, places: new kind."), "stil": p_str("zones: building style."),
                "floors_min": p_num("zones."), "floors_max": p_num("zones."), "density": p_num("zones: 0-1."),
                "direction": p_num("parkplatz: degrees."), "mode": p_enum("starts.", &["auto", "fuss"])}),
            &["map", "category"],
        ),
        spec(
            "player_start_choose",
            "Make one of the further starts the main start (they swap places).",
            json!({"map": p_map(), "index": {"type": "integer", "description": "Index in the list of further starts."}}),
            &["map", "index"],
        ),
    ]
}

pub fn call(s: &mut Session, name: &str, a: &Value) -> Option<Out> {
    Some(match name {
        "street_change" => edit(s, a, &|m| street_change(m, a)),
        "street_node_move" => edit(s, a, &|m| node_move(m, a)),
        "roundabout_add" => edit(s, a, &|m| {
            let r = f_or(a, "radius", 16.0)?.clamp(12.0, 24.0);
            street_round::add(m, [f(a, "x")?, f(a, "z")?], r, s_or(a, "name", ""))
        }),
        "roundabout_remove" => edit(s, a, &|m| {
            let n = street_round::remove_at(m, [f(a, "x")?, f(a, "z")?], f_or(a, "radius", 5.0)?);
            Ok(json!({"removed": n}))
        }),
        "items_change" => edit(s, a, &|m| {
            let hit = change::selection(a)?;
            let c = super::s(a, "category")?;
            let (r, ids) = change::change(m, c, a, &*hit)?;
            if c == "stops" {
                super::places::settle_stops(m, &ids, a)?;
            }
            Ok(r)
        }),
        "player_start_choose" => edit(s, a, &|m| {
            let i = a
                .get("index")
                .and_then(Value::as_u64)
                .ok_or("index missing")?;
            change::main_start(m, i as usize)
        }),
        _ => return None,
    })
}

/// Segment ids from `segments` or around `x`/`z`.
pub fn segments(m: &Map, a: &Value) -> Result<Vec<i64>, String> {
    let list = a.get("segments").and_then(Value::as_array);
    let mut ids: Vec<i64> = list
        .into_iter()
        .flatten()
        .filter_map(Value::as_i64)
        .collect();
    if a.get("x").is_some() && a.get("z").is_some() {
        let (p, r) = ([f(a, "x")?, f(a, "z")?], f_or(a, "radius", 5.0)?);
        let nodes = node_index(m);
        ids.extend(
            m.list("segmente")
                .iter()
                .filter(|s| {
                    polyline(s, &nodes)
                        .windows(2)
                        .any(|w| geo::dist(geo::closest(p, w[0], w[1]).0, p) <= r)
                })
                .filter_map(id),
        );
    }
    if ids.is_empty() {
        return Err("no street chosen: give segments, or x/z near a street".into());
    }
    Ok(ids)
}

fn street_change(m: &mut Map, a: &Value) -> Result<Value, String> {
    let get = |k: &str| a.get(k).and_then(Value::as_str);
    let c = Change {
        class: get("class"),
        name: get("name"),
        name_en: get("name_en"),
        bauart: get("bauart"),
        portal: get("portal"),
    };
    if c.class.is_none()
        && c.name.is_none()
        && c.name_en.is_none()
        && c.bauart.is_none()
        && c.portal.is_none()
    {
        return Err("give class, name, name_en, bauart or portal".into());
    }
    let ids = segments(m, a)?;
    Ok(json!({"changed": street_edit::change(m, &ids, &c)?}))
}

fn node_move(m: &mut Map, a: &Value) -> Result<Value, String> {
    let node = match a.get("node").and_then(Value::as_i64) {
        Some(n) => n,
        None => {
            let p = [f(a, "x")?, f(a, "z")?];
            let d = |n: &Value| geo::dist([num(n, "x"), num(n, "z")], p);
            m.list("knoten")
                .iter()
                .filter(|n| d(n) <= 15.0)
                .min_by(|x, y| d(x).total_cmp(&d(y)))
                .and_then(id)
                .ok_or("no node within 15 m")?
        }
    };
    let to = [f(a, "to_x")?, f(a, "to_z")?];
    let r = street_edit::move_node(m, node, to, b_or(a, "join", true))?;
    Ok(json!({"node": r.node, "x": r2(r.at[0]), "z": r2(r.at[1]), "joined": r.joined}))
}
