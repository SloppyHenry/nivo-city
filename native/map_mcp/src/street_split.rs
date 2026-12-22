//! Splitting an existing segment at junctions, with the rule of the editor
//! (`street_cut::cut`): the parts keep their inner points and their share of a stored `profil`.

use crate::geo::P;
use crate::map::Map;
use crate::street_add::{Added, MERGE, new_node};
use crate::street_cut::cut::{Cut, Entry, cut};
use crate::streets::{id, next_id, node_index, polyline};
use serde_json::{Value, json};

/// An inner point this close to a cut becomes the junction (m). Smaller than in the editor:
/// the new street has its heights already and must not move.
const VERTEX: f32 = 0.05;

/// Splits segment `seg` at the stations `cuts` (with their points); returns the node ids in
/// the order of `cuts`. A cut next to an end or another cut uses the node there.
pub fn split(
    map: &mut Map,
    seg: i64,
    cuts: &[(f32, P)],
    out: &mut Added,
) -> Result<Vec<i64>, String> {
    let mut order: Vec<usize> = (0..cuts.len()).collect();
    order.sort_by(|&i, &j| cuts[i].0.total_cmp(&cuts[j].0));
    let mut ids = vec![0i64; cuts.len()];
    // The part behind the last cut; it is the one the next cut divides.
    let mut rest = seg;
    for i in order {
        let pos = map
            .list("segmente")
            .iter()
            .position(|s| id(s) == Some(rest))
            .ok_or("segment vanished")?;
        let old = map.list("segmente")[pos].clone();
        let line = polyline(&old, &node_index(map));
        let node = |k: &str| old[k].as_f64().unwrap_or(0.0) as i64;
        let s = match cut(&line, &profile(&old), cuts[i].1, MERGE, VERTEX) {
            Cut::Start => {
                ids[i] = node("a");
                continue;
            }
            Cut::End => {
                ids[i] = node("b");
                continue;
            }
            Cut::At(s) => s,
        };
        let y = s
            .height()
            .map_or_else(|| map.ground(s.p[0], s.p[1]), |y| y as f32);
        ids[i] = new_node(map, s.p, y, out);
        rest = next_id(map.list("segmente"));
        let inner = old["points"].as_array().cloned().unwrap_or_default();
        let (a, b) = s.profiles.map_or((None, None), |(a, b)| (Some(a), Some(b)));
        let first = part(&old, &inner[..s.first.min(inner.len())], a);
        let second = part(&old, &inner[s.second.min(inner.len())..], b);
        let list = map.list_mut("segmente");
        list[pos] = first;
        list[pos]["b"] = json!(ids[i]);
        list.push(second);
        let last = list.last_mut().expect("second part");
        last["id"] = json!(rest);
        last["a"] = json!(ids[i]);
    }
    Ok(ids)
}

fn part(old: &Value, inner: &[Value], prof: Option<Vec<Entry>>) -> Value {
    let mut out = old.clone();
    let o = out.as_object_mut().expect("segment");
    // The parts keep their sampled points as polylines.
    o.remove("trasse");
    o.remove("profil");
    if let Some(p) = prof {
        o.insert("profil".into(), json!(p));
    }
    o.insert("points".into(), json!(inner));
    out
}

fn profile(seg: &Value) -> Vec<Entry> {
    seg.get("profil")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|e| Some([e.get(0)?.as_f64()?, e.get(1)?.as_f64()?]))
        .collect()
}
