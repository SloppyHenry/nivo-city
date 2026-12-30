//! Tools for the subway: stations, tracks and lines.

use super::*;
use crate::metro::doc::TRAINS;
use crate::subway;
use crate::subway_build::{self as build, Change, Look, Spot};
use crate::subway_lines::{self as lines, LineWish};
use crate::subway_words;

const WALLS: [&str; 3] = ["fliesen", "beton", "glas"];
const PLACES: [&str; 4] = ["a", "b", "c", "d"];

fn p_exits() -> Value {
    json!({"type": "array", "items": {"type": "string", "enum": PLACES},
        "description": "Stairs: a, b at the start of the axis (left, right), c, d at its end; a, c lead to one platform, b, d to the other. Default: every place that comes up on a sidewalk or free ground."})
}

fn p_id(d: &str) -> Value {
    json!({"type": "integer", "description": d})
}

pub fn specs() -> Vec<Value> {
    vec![
        spec(
            "metro_station_add",
            "Build a subway station right below the surface. It snaps to the axis of a street within 12 m (or onto a track, which it splits), connects itself to the nearest station within 600 m and extends that station's line; the second station starts a line. The stairs come up 9.4 m beside the axis: on the sidewalk of a MAIN street, or on open ground. Refused with the reason and the nearest place that fits if a house, roadway, water or slope (more than 0.3 m over its length) is in the way. Stations about 200 to 400 m apart work well.",
            json!({"map": p_map(), "x": p_num("Middle x."), "z": p_num("Middle z."), "name": p_str("Name of the station."),
                "heading": p_num("Direction of the axis in degrees away from streets: 0 = east, 90 = south (default 0)."),
                "modules": {"type": "integer", "description": "Length in modules of 16 m, 2-4 (default 4). A car is 15 m long."},
                "wall": p_enum("Wall style (default fliesen).", &WALLS), "exits": p_exits(),
                "snap": {"type": "boolean", "description": "Snap to streets and tracks (default true)."},
                "connect": {"type": "boolean", "description": "Connect to the nearest station (default true)."}}),
            &["map", "x", "z"],
        ),
        spec(
            "metro_station_change",
            "Rename, move, turn or lengthen a station, change its walls or stairs; its tracks follow. Only given fields change.",
            json!({"map": p_map(), "station": p_id("Station id (metro_info)."), "name": p_str("New name."),
                "to_x": p_num("New x."), "to_z": p_num("New z."), "heading": p_num("New direction in degrees: 0 = east, 90 = south."),
                "modules": {"type": "integer", "description": "2-4 modules of 16 m."},
                "wall": p_enum("Wall style.", &WALLS), "exits": p_exits(),
                "exits_auto": {"type": "boolean", "description": "Choose the stairs anew."}}),
            &["map", "station"],
        ),
        spec(
            "metro_track_add",
            "Connect two stations with a track. Without points the calmest way is found, around obstacles if needed, and it dives below rivers and valleys by itself. Limits: curves at least 60 m, grade at most 4 %, 1 m of earth to garages, road tunnels and other tracks. A line that ends at one of the stations is extended.",
            json!({"map": p_map(), "from": p_id("Station id."), "to": p_id("Station id."),
                "points": p_points("Optional points on the way [[x, z], ...], at least 12 m apart."),
                "depths": {"type": "array", "items": {"type": ["number", "null"]}, "description": "Optional rail depth below the surface in m per point (6 or more), null = automatic."},
                "replace": {"type": "boolean", "description": "Build an existing track between them anew."}}),
            &["map", "from", "to"],
        ),
        spec(
            "metro_line_set",
            "Create a line (without 'line') or change one: name, colour, stops in order, seconds between trains, cars, kind of trains. Lines grow by themselves while building; use this for names, colours and other routes.",
            json!({"map": p_map(), "line": p_id("Line id to change (metro_info)."), "name": p_str("Name, e.g. U1."),
                "color": p_str("Six hex digits, e.g. 22e7ff."),
                "stops": {"type": "array", "items": {"type": "integer"}, "description": "Station ids in order; neighbours need a track."},
                "headway": p_num("Seconds between trains, 30-3600 (default 120)."),
                "cars": {"type": "integer", "description": "1-4 cars of 15 m (default: as long as the shortest platform allows)."},
                "train": {"type": "string", "enum": TRAINS, "description": "Kind of trains: stadtbahn (standard, also called alt), nachtlinie or modern (LED ceiling)."}}),
            &["map"],
        ),
        spec(
            "metro_remove",
            "Remove a station, track or line by id. The tracks on both sides of a removed station become one if curves and grade allow.",
            json!({"map": p_map(), "kind": p_enum("What.", &["station", "track", "line"]), "id": p_id("Id (metro_info).")}),
            &["map", "kind", "id"],
        ),
        spec(
            "metro_info",
            "The whole subway: stations (place, depth, stairs, lines), tracks (length, smallest radius, steepest grade), lines, and everything the check finds.",
            json!({"map": p_map()}),
            &["map"],
        ),
    ]
}

pub fn call(s: &mut Session, name: &str, a: &Value) -> Option<Out> {
    Some(match name {
        "metro_station_add" => edit(s, a, &|m| {
            let spot = Spot {
                at: [f(a, "x")?.into(), f(a, "z")?.into()],
                heading: heading(a)?.unwrap_or(0.0),
                modules: modules(a)?.unwrap_or(4.0),
                snap: b_or(a, "snap", true),
                link: b_or(a, "connect", true),
            };
            build::station_add(m, &spot, look(a)?)
        }),
        "metro_station_change" => edit(s, a, &|m| {
            let to = match (a.get("to_x"), a.get("to_z")) {
                (None, None) => None,
                _ => Some([f(a, "to_x")?.into(), f(a, "to_z")?.into()]),
            };
            let c = Change {
                to,
                heading: heading(a)?,
                modules: modules(a)?,
            };
            build::station_change(
                m,
                id(a, "station")?,
                &c,
                look(a)?,
                b_or(a, "exits_auto", false),
            )
        }),
        "metro_track_add" => edit(s, a, &|m| {
            let ends = [id(a, "from")?, id(a, "to")?];
            build::track_add(m, ends, &via(a)?, b_or(a, "replace", false))
        }),
        "metro_line_set" => edit(s, a, &|m| {
            let line = a.get("line").map(|_| id(a, "line")).transpose()?;
            lines::line_set(m, line, line_wish(a)?)
        }),
        "metro_remove" => edit(s, a, &|m| {
            let kind = super::s(a, "kind")?;
            if !matches!(kind, "station" | "track" | "line") {
                return Err("kind: station, track or line".into());
            }
            lines::remove(m, kind, id(a, "id")?)
        }),
        "metro_info" => id_arg(a).and_then(|id| s.get(id)).and_then(|o| {
            let (doc, found) = subway::findings(&o.map)?;
            text(subway_words::all(&doc, &subway::site(&o.map), &found))
        }),
        _ => return None,
    })
}

fn id(a: &Value, k: &str) -> Result<u32, String> {
    let v = a.get(k).and_then(Value::as_f64);
    v.filter(|v| v.fract() == 0.0 && (1.0..=1e9).contains(v))
        .map(|v| v as u32)
        .ok_or(format!("argument {k} (id) missing"))
}

fn heading(a: &Value) -> Result<Option<f64>, String> {
    let v = a.get("heading").map(|_| f(a, "heading")).transpose()?;
    Ok(v.map(|v| {
        let h = f64::from(v).to_radians().rem_euclid(std::f64::consts::TAU);
        if h > std::f64::consts::PI {
            h - std::f64::consts::TAU
        } else {
            h
        }
    }))
}

fn modules(a: &Value) -> Result<Option<f64>, String> {
    let v = a.get("modules").map(|_| f(a, "modules")).transpose()?;
    match v {
        Some(v) if !(2.0..=4.0).contains(&v) || v.fract() != 0.0 => {
            Err("modules: 2, 3 or 4".into())
        }
        v => Ok(v.map(f64::from)),
    }
}

fn look(a: &Value) -> Result<Look, String> {
    let word = |k: &str| a.get(k).map(|_| s(a, k).map(str::to_owned)).transpose();
    let wall = word("wall")?;
    if wall.as_deref().is_some_and(|w| !WALLS.contains(&w)) {
        return Err(format!("wall: {}", WALLS.join(", ")));
    }
    let exits = a.get("exits").and_then(Value::as_array).map(|l| {
        let has = |p: &&&str| l.iter().any(|v| v.as_str() == Some(**p));
        PLACES.iter().filter(has).map(|p| p.to_string()).collect()
    });
    Ok(Look {
        name: word("name")?,
        wall,
        exits,
    })
}

type Points = Vec<([f64; 2], Option<f64>)>;

fn via(a: &Value) -> Result<Points, String> {
    if a.get("points").is_none() {
        return Ok(Vec::new());
    }
    let pts = points(a, "points", 0)?;
    let depths = a.get("depths").and_then(Value::as_array);
    if depths.is_some_and(|d| d.len() != pts.len()) {
        return Err("depths: one per point (null = automatic)".into());
    }
    let one = |(i, p): (usize, &P)| {
        let deep = depths.and_then(|d| d[i].as_f64());
        if deep.is_some_and(|d| !(5.9..=40.0).contains(&d)) {
            return Err("depths: 6 to 40 m below the surface".to_string());
        }
        Ok((p.map(f64::from), deep))
    };
    pts.iter().enumerate().map(one).collect()
}

fn line_wish(a: &Value) -> Result<LineWish, String> {
    let word = |k: &str| a.get(k).map(|_| s(a, k).map(str::to_owned)).transpose();
    let color = word("color")?.map(|c| c.trim_start_matches('#').to_lowercase());
    if color
        .as_ref()
        .is_some_and(|c| c.len() != 6 || !c.chars().all(|c| c.is_ascii_hexdigit()))
    {
        return Err("color: six hex digits, e.g. 22e7ff".into());
    }
    let headway = a.get("headway").map(|_| f(a, "headway")).transpose()?;
    if headway.is_some_and(|h| !(30.0..=3600.0).contains(&h)) {
        return Err("headway: 30 to 3600 seconds".into());
    }
    let cars = a.get("cars").map(|_| id(a, "cars")).transpose()?;
    if cars.is_some_and(|c| c > 4) {
        return Err("cars: 1 to 4".into());
    }
    let train = word("train")?;
    if train.as_deref().is_some_and(|t| !TRAINS.contains(&t)) {
        return Err(format!("train: one of {}", TRAINS.join(", ")));
    }
    let stops = a.get("stops").and_then(Value::as_array).map(|l| {
        let one = |v: &Value| v.as_u64().and_then(|v| u32::try_from(v).ok());
        l.iter()
            .map(one)
            .collect::<Option<Vec<u32>>>()
            .ok_or("stops: station ids expected")
    });
    Ok(LineWish {
        name: word("name")?,
        color,
        stops: stops.transpose()?,
        headway: headway.map(f64::from),
        cars,
        train,
    })
}
