//! Map -> input of the shared map check (`map_check::input::Input`), the counterpart of
//! `MapCheckPack` in GDScript: same flags, same street lines (heights from `profil`), same
//! grade and radius tables, same reach of gates and turning circles.

use crate::catalog;
use crate::map::Map;
use crate::map_check::areas::Poly;
use crate::map_check::input::*;
use crate::streets::{id, num};
use serde_json::Value;
use std::collections::HashMap;

const ANCHOR_REACH: f32 = 30.0;
const HOUSE_HALF: f32 = 5.0;

pub fn input(map: &Map) -> Input {
    let cat = catalog::get();
    let mut inp = Input::default();
    let ids: HashMap<i64, usize> = map
        .list("knoten")
        .iter()
        .enumerate()
        .filter_map(|(i, n)| Some((id(n)?, i)))
        .collect();
    inp.node_count = map.list("knoten").len();
    for seg in map.list("segmente") {
        let end = |k: &str| ids.get(&(seg.get(k).and_then(Value::as_f64).unwrap_or(-1.0) as i64));
        let (Some(&a), Some(&b)) = (end("a"), end("b")) else {
            continue;
        };
        let line = line(&map.list("knoten")[a], seg, &map.list("knoten")[b]);
        let start = inp.pts.len();
        inp.segs.push(Seg {
            start,
            count: line.len(),
            cls: cat.class_index(seg.get("class").and_then(Value::as_str).unwrap_or("")),
            flags: flags(seg),
            a,
            b,
        });
        inp.pts.extend(line);
    }
    inp.grades = grades(map);
    inp.radii = cat.classes.iter().map(|c| c.min_radius).collect();
    for g in map.list("tore").iter().chain(map.list("wendehammer")) {
        inp.anchors.push([num(g, "x"), num(g, "z"), ANCHOR_REACH]);
    }
    inp.plazas = map.list("plaetze").iter().map(plaza).collect();
    inp.houses = map.sub("gebaeude", "gesetzt").iter().map(house).collect();
    inp.stops = map
        .list("haltepunkte")
        .iter()
        .map(|s| [num(s, "x"), num(s, "z")])
        .collect();
    let ps = map.doc.get("spieler_start").cloned().unwrap_or(Value::Null);
    inp.start = Start {
        x: num(&ps, "x"),
        z: num(&ps, "z"),
        rot: num(&ps, "rot"),
        set: ps.get("gesetzt").and_then(Value::as_bool).unwrap_or(false),
    };
    inp.water = match &map.terrain {
        Some(t) => t.water_view(map.canal()),
        None => crate::map_check::water::Water {
            canal: map.canal(),
            ..Default::default()
        },
    };
    inp.tunnels = true;
    inp.zones = map
        .list("zonen")
        .iter()
        .map(|z| poly(z.get("punkte")))
        .collect();
    inp.blocked = map
        .list("orte")
        .iter()
        .filter(|o| o.get("art").and_then(Value::as_str) == Some("sperrzone"))
        .map(|o| poly(o.get("punkte")))
        .collect();
    inp.starts = std::iter::once([inp.start.x, inp.start.z])
        .chain(
            map.list("starts")
                .iter()
                .map(|s| [num(s, "x"), num(s, "z")]),
        )
        .collect();
    inp
}

/// Grade limit per class: game table with the map's own `max_steigung` on top.
pub fn grades(map: &Map) -> Vec<f32> {
    let mut out: Vec<f32> = catalog::get().classes.iter().map(|c| c.max_grade).collect();
    for (i, v) in map.list("max_steigung").iter().enumerate() {
        let v = v.as_f64().unwrap_or(0.0) as f32;
        if i < out.len() && v > 0.0 {
            out[i] = v;
        }
    }
    out
}

pub fn flags(seg: &Value) -> i32 {
    let kind = seg.get("kind").and_then(Value::as_str).unwrap_or("");
    let mut f = 0;
    if matches!(kind, "strasse" | "bruecke") {
        f |= DRIVABLE;
    }
    if kind == "bruecke" {
        f |= CANAL_BRIDGE;
    }
    if kind == "parkweg" {
        f |= PATH;
    }
    if kind == "gleis" {
        f |= RAIL;
    }
    match seg.get("bauart").and_then(Value::as_str) {
        Some("bruecke") => f |= BUILT_BRIDGE,
        Some("tunnel") => f |= BUILT_TUNNEL,
        _ => {}
    }
    if seg
        .get("profil")
        .and_then(Value::as_array)
        .is_some_and(|p| !p.is_empty())
    {
        f |= PROFILE;
    }
    f
}

/// x, z, y per point from node a over the inner points to node b; heights from `profil`.
pub fn line(na: &Value, seg: &Value, nb: &Value) -> Vec<[f32; 3]> {
    let mut out = vec![[num(na, "x"), num(na, "z"), num(na, "y")]];
    for p in seg
        .get("points")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
    {
        let f = |i: usize| p.get(i).and_then(Value::as_f64).unwrap_or(0.0) as f32;
        out.push([f(0), f(1), f(2)]);
    }
    out.push([num(nb, "x"), num(nb, "z"), num(nb, "y")]);
    if let Some(prof) = seg
        .get("profil")
        .and_then(Value::as_array)
        .filter(|p| p.len() >= 2)
    {
        apply_profile(&mut out, prof);
    }
    out
}

fn apply_profile(line: &mut [[f32; 3]], prof: &[Value]) {
    let e = |k: usize, i: usize| prof[k].get(i).and_then(Value::as_f64).unwrap_or(0.0) as f32;
    let mut s = 0.0;
    let mut k = 0;
    for i in 0..line.len() {
        if i > 0 {
            s += (line[i][0] - line[i - 1][0]).hypot(line[i][1] - line[i - 1][1]);
        }
        while k + 2 < prof.len() && e(k + 1, 0) < s {
            k += 1;
        }
        let k1 = (k + 1).min(prof.len() - 1);
        let span = e(k1, 0) - e(k, 0);
        let t = if span > 1e-6 {
            ((s - e(k, 0)) / span).clamp(0.0, 1.0)
        } else {
            0.0
        };
        line[i][2] = e(k, 1) + (e(k1, 1) - e(k, 1)) * t;
    }
}

fn plaza(p: &Value) -> Plaza {
    let (mut rx, mut ry) = (num(p, "rx"), num(p, "ry"));
    if p.get("kind").and_then(Value::as_str) == Some("rund") || rx <= 0.0 {
        rx = num(p, "radius").max(1.0);
        ry = rx;
    }
    Plaza {
        x: num(p, "x"),
        z: num(p, "z"),
        rx,
        rz: ry,
        angle: num(p, "angle_deg").to_radians(),
    }
}

/// Placed building as rectangle. `rot` is stored in degrees; the check works in radians.
fn house(h: &Value) -> House {
    let key = h.get("key").and_then(Value::as_str).unwrap_or("");
    let (hx, hz) = catalog::get()
        .building_rect(key)
        .map_or((HOUSE_HALF, HOUSE_HALF), |r| (r[2] * 0.5, r[3] * 0.5));
    House {
        x: num(h, "x"),
        z: num(h, "z"),
        rot: num(h, "rot").to_radians(),
        hx,
        hz,
    }
}

pub fn poly(v: Option<&Value>) -> Poly {
    v.and_then(Value::as_array)
        .into_iter()
        .flatten()
        .map(|p| {
            let f = |i: usize| p.get(i).and_then(Value::as_f64).unwrap_or(0.0) as f32;
            [f(0), f(1)]
        })
        .collect()
}
