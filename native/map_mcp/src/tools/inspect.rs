//! Read-only tools: catalog, overview, region, height profile, street network, check, preview.

use super::*;
use crate::catalog;
use crate::check;
use crate::geo;
use crate::map::Map;
use crate::streets::{id, node_index, num, polyline};
use crate::{preview, preview_ground};
use std::collections::HashMap;

const SECTIONS: [&str; 7] = [
    "street_classes",
    "buildings",
    "plants",
    "kinds",
    "landscape",
    "limits",
    "all",
];

pub fn specs() -> Vec<Value> {
    vec![
        spec(
            "catalog",
            "What can be built: street classes (width, grade limit, curve radius), building models (by quarter, footprint), plants and decoration (by tab, presets), kinds of zones/places/stops, landscape templates, format limits.",
            json!({"section": p_enum("Part of the catalog (default all, without model lists).", &SECTIONS), "filter": p_str("Only keys containing this text.")}),
            &[],
        ),
        spec(
            "map_overview",
            "Summary of an open map: size, bounds, counts, terrain heights, street length per class, network parts, subway, performance budget (houses, plants, street lights in percent of the limit; stay below 100).",
            json!({"map": p_map()}),
            &["map"],
        ),
        spec(
            "map_region",
            "Everything inside a box: nodes, segments, houses, plants, stops, zones, places, subway stations (with ids/indices for removal), at most 'limit' per kind.",
            json!({"map": p_map(), "area": p_box("Box in m."), "limit": {"type": "integer", "description": "Default 200."}}),
            &["map", "area"],
        ),
        spec(
            "terrain_profile",
            "Ground height, water level and grade along a line, sampled every 'step' m; where 'water' is set the spot is under water, whatever 'ground' says (plan streets and bridges with it).",
            json!({"map": p_map(), "points": p_points("Line [[x, z], ...]."), "step": p_num("m (default 10).")}),
            &["map", "points"],
        ),
        spec(
            "street_network",
            "Street graph: nodes (id, position, height, degree) and segments (id, ends, class, kind, name, length, bauart), optionally only inside a box.",
            json!({"map": p_map(), "area": p_box("Optional box.")}),
            &["map"],
        ),
        spec(
            "map_check",
            "Run the editor's map check ('Bereit zum Spielen?': loose ends, separate network parts, steep streets, tight curves, houses without street or in water, start, stops, tunnels, zones, subway) plus houses on streets, overlapping houses and unknown models. ready = no errors. 'budget' shows how full the map is.",
            json!({"map": p_map(), "limit": {"type": "integer", "description": "Findings listed (default 60)."}}),
            &["map"],
        ),
        spec(
            "map_preview",
            "Top view as PNG (night colours: streets warm by class, bridges light blue, tunnels grey, houses amber, plants green, start white, roundabouts and squares lilac, car parks and other places magenta, stops blue, subway tracks in the colour of their line with pale station boxes, findings orange crosses). Faint grid line every 100 m (500 m when zoomed out).",
            json!({"map": p_map(), "size": {"type": "integer", "description": "Longest side in px (64-2048, default 768)."},
                "area": p_box("Optional box (default whole map)."), "heights": {"type": "boolean", "description": "Contour lines and lighter high ground (default true); 'contour_step_m' in the answer is the height between two lines, every fifth is stronger."}, "findings": {"type": "boolean", "description": "Mark check findings (default true)."}}),
            &["map"],
        ),
    ]
}

pub fn call(s: &mut Session, name: &str, a: &Value) -> Option<Out> {
    if name == "catalog" {
        return Some(catalog_tool(a));
    }
    if !matches!(
        name,
        "map_overview"
            | "map_region"
            | "terrain_profile"
            | "street_network"
            | "map_check"
            | "map_preview"
    ) {
        return None;
    }
    let m = match id_arg(a).and_then(|id| s.get(id)) {
        Ok(o) => &o.map,
        Err(e) => return Some(Err(e)),
    };
    Some(match name {
        "map_overview" => text(overview(m)),
        "map_region" => region(m, a),
        "terrain_profile" => profile(m, a),
        "street_network" => network(m, a),
        "map_check" => check_tool(m, a),
        _ => preview_tool(m, a),
    })
}

fn catalog_tool(a: &Value) -> Out {
    let raw = &catalog::get().raw;
    let filter = s_or(a, "filter", "");
    let keep = |v: &Value| -> Value {
        match v {
            Value::Object(o) => Value::Object(
                o.iter()
                    .filter(|(k, _)| k.contains(filter))
                    .map(|(k, v)| (k.clone(), v.clone()))
                    .collect(),
            ),
            _ => v.clone(),
        }
    };
    let v = match s_or(a, "section", "all") {
        "street_classes" => raw["street_classes"].clone(),
        "buildings" => {
            let home = raw["buildings"]["home"].as_str().unwrap_or("");
            json!({"quarters_of_home_city": raw["buildings"]["cities"][home],
                "only_by_houses_place": raw["buildings"]["by_hand"],
                "by_hand_note": "Pubs, bars and clubs: never drawn when streets or zones are filled. The rect includes the terrace, which must not lie on the sidewalk; kneipe_ecke needs a street corner (+x side on the second street), strandbar the water bank. RIDES: big wheels people ride in; keep tall houses 65 m to its left and right free, that wide is the wheel.",
                "models": keep(&raw["buildings"]["models"]),
                "note": "rect = [x, z, width, depth] of the footprint in local coordinates; the front is local -z."})
        }
        "plants" => {
            json!({"tabs": raw["plants"]["tabs"], "labels": keep(&raw["plants"]["labels"]), "presets": raw["plants"]["presets"]})
        }
        "kinds" => {
            json!({"segment_kinds": raw["segment_kinds"], "stops": raw["stops"], "zones": raw["zones"], "places": raw["places"]})
        }
        "landscape" => raw["landscape"].clone(),
        "limits" => {
            json!({"limits": raw["limits"], "options": raw["options"], "soils": raw["soils"], "terrain": raw["terrain"], "templates": raw["templates"]})
        }
        _ => json!({
            "street_classes": raw["street_classes"], "segment_kinds": raw["segment_kinds"],
            "building_quarters": raw["buildings"]["cities"][raw["buildings"]["home"].as_str().unwrap_or("")].as_object().map(|o| o.keys().cloned().collect::<Vec<_>>()),
            "building_models": raw["buildings"]["models"].as_object().map(|o| o.len()),
            "plant_tabs": raw["plants"]["tabs"].as_object().map(|o| o.keys().cloned().collect::<Vec<_>>()),
            "plant_presets": raw["plants"]["presets"].as_object().map(|o| o.keys().cloned().collect::<Vec<_>>()),
            "stops": raw["stops"], "zones": raw["zones"], "places": raw["places"],
            "landscape_templates": raw["landscape"]["templates"],
            "hint": "Ask section=buildings or plants (with filter) for model keys."}),
    };
    text(v)
}

pub fn overview(m: &Map) -> Value {
    let cat = catalog::get();
    let nodes = node_index(m);
    let mut by_class: HashMap<String, f32> = HashMap::new();
    for seg in m.list("segmente") {
        let kind = seg.get("kind").and_then(Value::as_str).unwrap_or("");
        let cls = seg.get("class").and_then(Value::as_str).unwrap_or("");
        let key = if kind == "strasse" {
            cls.to_string()
        } else {
            format!("{kind}:{cls}")
        };
        *by_class.entry(key).or_default() += geo::length(&polyline(seg, &nodes));
    }
    let lengths: serde_json::Map<String, Value> = by_class
        .into_iter()
        .map(|(k, v)| (k, json!(v.round())))
        .collect();
    let terrain = m.terrain.as_ref().map(|t| {
        let (lo, hi) = t.heights.iter().fold((f32::MAX, f32::MIN), |a, h| (a.0.min(*h), a.1.max(*h)));
        json!({"grid": [t.cols, t.rows], "cell": t.cell, "origin": [t.ox, t.oz], "min_height": lo, "max_height": hi,
            "sea_cells": t.water.iter().filter(|w| **w != 0).count(), "rivers": t.rivers.len(), "lakes": t.lakes.len()})
    });
    let findings = check::run(m);
    let errors = findings.iter().filter(|f| f.severity == "fehler").count();
    let _ = cat;
    let subway =
        crate::subway::read(m).map_or_else(|e| json!(e), |d| crate::subway_words::overview(&d));
    json!({
        "name": m.name(), "size": m.doc.get("groesse"), "bounds": m.bounds(),
        "player_start": m.doc.get("spieler_start"),
        "counts": {"nodes": m.list("knoten").len(), "segments": m.list("segmente").len(),
            "houses": m.sub("gebaeude", "gesetzt").len(), "plants": m.sub("gruen", "objekte").len(),
            "green_areas": m.sub("gruen", "flaechen").len(), "stops": m.list("haltepunkte").len(),
            "zones": m.list("zonen").len(), "places": m.list("orte").len(), "starts": m.list("starts").len() + 1, "props": m.list("props").len()},
        "options": crate::options::current(m), "street_length_m": lengths, "terrain": terrain,
        "subway": subway, "budget": crate::budget::measure(m), "check": {"errors": errors, "hints": findings.len() - errors},
    })
}

fn inside(b: [f32; 4], p: P) -> bool {
    p[0] >= b[0] && p[0] <= b[2] && p[1] >= b[1] && p[1] <= b[3]
}

fn region(m: &Map, a: &Value) -> Out {
    let b = area(a, "area")?.ok_or("area missing")?;
    let limit = a.get("limit").and_then(Value::as_u64).unwrap_or(200) as usize;
    let nodes = node_index(m);
    let pick = |list: &[Value]| -> Vec<Value> {
        list.iter()
            .enumerate()
            .filter(|(_, v)| inside(b, [num(v, "x"), num(v, "z")]))
            .take(limit)
            .map(|(i, v)| {
                let mut v = v.clone();
                v["index"] = json!(i);
                v
            })
            .collect()
    };
    let segs: Vec<Value> = m.list("segmente").iter()
        .filter(|s| polyline(s, &nodes).iter().any(|p| inside(b, *p)))
        .take(limit)
        .map(|s| json!({"id": id(s), "a": s["a"], "b": s["b"], "class": s["class"], "kind": s["kind"], "name": s["name"], "name_en": s.get("name_en").and_then(Value::as_str).unwrap_or(""), "bauart": s.get("bauart")}))
        .collect();
    let polys = |list: &[Value], key: &str| -> Vec<Value> {
        list.iter()
            .enumerate()
            .filter(|(_, v)| {
                crate::pack::poly(v.get(key)).iter().any(|p| inside(b, *p))
                    || inside(b, [num(v, "x"), num(v, "z")])
            })
            .take(limit)
            .map(|(i, v)| json!({"index": i, "art": v.get("art"), "name": v.get("name")}))
            .collect()
    };
    let halls = crate::subway_words::stations(m, limit, &|p| inside(b, p))?;
    text(json!({
        "nodes": pick(m.list("knoten")), "segments": segs,
        "houses": pick(m.sub("gebaeude", "gesetzt")), "plants": pick(m.sub("gruen", "objekte")),
        "stops": pick(m.list("haltepunkte")), "zones": polys(m.list("zonen"), "punkte"), "places": polys(m.list("orte"), "punkte"),
        "starts": pick(m.list("starts")), "props": pick(m.list("props")), "roundabouts": pick(m.list("plaetze")),
        "green_areas": polys(m.sub("gruen", "flaechen"), "points"), "subway_stations": halls,
        "water_works": m.terrain.as_ref().map(|t| polys(crate::shore::list(t), "punkte")).unwrap_or_default(),
    }))
}

fn profile(m: &Map, a: &Value) -> Out {
    let pts = points(a, "points", 2)?;
    let step = f_or(a, "step", 10.0)?.clamp(1.0, 200.0);
    let water = m.terrain.as_ref().map(|t| t.water_view(m.canal()));
    let total = geo::length(&pts);
    let n = ((total / step).ceil() as usize).min(2000);
    let mut out = Vec::new();
    let mut prev: Option<f32> = None;
    for k in 0..=n {
        let s = (k as f32 * step).min(total);
        let (p, _) = geo::at(&pts, s);
        let g = m.ground(p[0], p[1]);
        let lv = water.as_ref().map_or(f32::NAN, |w| w.level(p[0], p[1]));
        let grade = prev.map_or(0.0, |h| (g - h) / step);
        prev = Some(g);
        out.push(json!({"s": s.round(), "x": p[0].round(), "z": p[1].round(), "ground": (g * 10.0).round() / 10.0,
            "water": if lv.is_nan() { Value::Null } else { json!((lv * 10.0).round() / 10.0) },
            "grade": (grade * 1000.0).round() / 1000.0}));
    }
    text(json!({"length": total.round(), "samples": out}))
}

fn network(m: &Map, a: &Value) -> Out {
    let b = area(a, "area")?;
    let nodes = node_index(m);
    let mut deg: HashMap<i64, usize> = HashMap::new();
    for s in m.list("segmente") {
        for k in ["a", "b"] {
            *deg.entry(s[k].as_f64().unwrap_or(-1.0) as i64).or_default() += 1;
        }
    }
    let ns: Vec<Value> = m.list("knoten").iter()
        .filter(|n| b.is_none_or(|b| inside(b, [num(n, "x"), num(n, "z")])))
        .map(|n| json!({"id": id(n), "x": n["x"], "z": n["z"], "y": n["y"], "degree": deg.get(&id(n).unwrap_or(-1)).copied().unwrap_or(0)}))
        .collect();
    let ss: Vec<Value> = m.list("segmente").iter()
        .filter(|s| b.is_none_or(|b| polyline(s, &nodes).iter().any(|p| inside(b, *p))))
        .map(|s| json!({"id": id(s), "a": s["a"], "b": s["b"], "class": s["class"], "kind": s["kind"], "name": s["name"], "name_en": s.get("name_en").and_then(Value::as_str).unwrap_or(""),
            "length": geo::length(&polyline(s, &nodes)).round(), "bauart": s.get("bauart"), "portal": s.get("portal_stil"), "points": s["points"].as_array().map_or(0, Vec::len)}))
        .collect();
    text(json!({"nodes": ns, "segments": ss}))
}

fn check_tool(m: &Map, a: &Value) -> Out {
    let limit = a.get("limit").and_then(Value::as_u64).unwrap_or(60) as usize;
    let f = check::run(m);
    let errors = f.iter().filter(|x| x.severity == "fehler").count();
    let mut counts: HashMap<String, usize> = HashMap::new();
    for x in &f {
        *counts.entry(x.id.clone()).or_default() += 1;
    }
    let mut sorted: Vec<&check::Finding> = f.iter().collect();
    sorted.sort_by_key(|x| x.severity != "fehler");
    text(
        json!({"ready": errors == 0, "errors": errors, "hints": f.len() - errors, "by_kind": counts, "budget": crate::budget::measure(m),
        "findings": sorted.iter().take(limit).map(|x| x.json()).collect::<Vec<_>>()}),
    )
}

fn preview_tool(m: &Map, a: &Value) -> Out {
    let b = area(a, "area")?.unwrap_or_else(|| preview::default_box(m));
    let size = a.get("size").and_then(Value::as_u64).unwrap_or(768) as usize;
    let findings = b_or(a, "findings", true).then(|| check::run(m));
    let contours = b_or(a, "heights", true)
        .then(|| preview_ground::contour_step(m, b))
        .flatten();
    let img = preview::render(m, b, size, contours, findings.as_deref());
    image(
        &img.png(),
        json!({"width": img.w, "height": img.h, "box": img.box_, "meters_per_pixel": img.mpp, "contour_step_m": contours,
        "orientation": "x to the right, z downwards"}),
    )
}
