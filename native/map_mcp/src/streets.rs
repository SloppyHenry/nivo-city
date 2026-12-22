//! Reading the street network (`knoten`/`segmente`) and removing streets. Drawing is in
//! `street_add`, splitting in `street_split`, heights in `street_line` and `levels`.

use crate::geo::P;
use crate::map::Map;
use serde_json::Value;
use std::collections::HashMap;

pub fn node_index(map: &Map) -> HashMap<i64, P> {
    map.list("knoten")
        .iter()
        .filter_map(|n| Some((id(n)?, [num(n, "x"), num(n, "z")])))
        .collect()
}

pub fn id(v: &Value) -> Option<i64> {
    v.get("id").and_then(Value::as_f64).map(|f| f as i64)
}

pub fn num(v: &Value, k: &str) -> f32 {
    v.get(k).and_then(Value::as_f64).unwrap_or(0.0) as f32
}

/// Polyline (xz) of segment `s`: node a, inner points, node b.
pub fn polyline(s: &Value, nodes: &HashMap<i64, P>) -> Vec<P> {
    let end = |k: &str| {
        s.get(k)
            .and_then(Value::as_f64)
            .and_then(|f| nodes.get(&(f as i64)).copied())
    };
    let (Some(a), Some(b)) = (end("a"), end("b")) else {
        return Vec::new();
    };
    let mut out = vec![a];
    for p in s
        .get("points")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
    {
        let f = |i: usize| p.get(i).and_then(Value::as_f64).unwrap_or(0.0) as f32;
        out.push([f(0), f(1)]);
    }
    out.push(b);
    out
}

pub fn next_id(list: &[Value]) -> i64 {
    list.iter().filter_map(id).max().map_or(0, |m| m + 1)
}

/// Rounded to 1 cm / 1 mm for the file.
pub fn r2(v: f32) -> f64 {
    (v as f64 * 100.0).round() / 100.0
}

pub fn r3(v: f32) -> f64 {
    (v as f64 * 1000.0).round() / 1000.0
}

/// Height of a stored `profil` at station `s`; None without one.
pub fn profile_at(seg: &Value, s: f32) -> Option<f32> {
    let p = seg.get("profil")?.as_array()?;
    let e: Vec<(f32, f32)> = p
        .iter()
        .filter_map(|e| Some((e.get(0)?.as_f64()? as f32, e.get(1)?.as_f64()? as f32)))
        .collect();
    let k = e.windows(2).position(|w| s <= w[1].0)?;
    let (a, b) = (e[k], e[k + 1]);
    let t = if b.0 - a.0 > 1e-6 {
        (s - a.0) / (b.0 - a.0)
    } else {
        0.0
    };
    Some(a.1 + (b.1 - a.1) * t.clamp(0.0, 1.0))
}

/// Removes segments by id and then every node no segment uses any more.
pub fn remove(map: &mut Map, ids: &[i64]) -> usize {
    let before = map.list("segmente").len();
    map.list_mut("segmente")
        .retain(|s| !id(s).is_some_and(|i| ids.contains(&i)));
    let removed = before - map.list("segmente").len();
    let used: std::collections::HashSet<i64> = map
        .list("segmente")
        .iter()
        .flat_map(|s| ["a", "b"].map(|k| s.get(k).and_then(Value::as_f64).unwrap_or(-1.0) as i64))
        .collect();
    map.list_mut("knoten")
        .retain(|n| id(n).is_some_and(|i| used.contains(&i)));
    removed
}
