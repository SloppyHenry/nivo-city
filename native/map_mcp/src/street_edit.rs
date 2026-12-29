//! Changing streets that exist: class, name and construction of segments, and moving a
//! junction or street end with everything attached to it (`RoadEdit`, `RoadMove`).

use crate::catalog;
use crate::geo::{self, P};
use crate::levels::{self, Ground};
use crate::map::Map;
use crate::street_add::Added;
use crate::street_snap::snap;
use crate::street_split::split;
use crate::streets::{id, node_index, polyline, r2, r3, remove};
use serde_json::{Value, json};

/// Classes of paths (`MapPlan.PARK_CLASSES`): kind `parkweg`.
const PATHS: [&str; 3] = ["FOOTPATH", "GRAVEL", "FOREST"];

#[derive(Default)]
pub struct Change<'a> {
    pub class: Option<&'a str>,
    pub name: Option<&'a str>,
    pub name_en: Option<&'a str>,
    /// `auto`, `bruecke` or `tunnel`.
    pub bauart: Option<&'a str>,
    /// `auto`, `beton` or `naturstein` (`TunnelPortal`).
    pub portal: Option<&'a str>,
}

fn hand(seg: &Value) -> bool {
    seg.get("profil_hand").and_then(Value::as_bool) == Some(true)
}

fn kind(seg: &Value) -> &str {
    seg.get("kind").and_then(Value::as_str).unwrap_or("")
}

/// Changes the segments `ids`; the number changed.
pub fn change(map: &mut Map, ids: &[i64], c: &Change) -> Result<usize, String> {
    if c.class.is_some_and(|k| catalog::get().class(k).is_none()) {
        return Err("unknown street class; see catalog street_classes".into());
    }
    if c.bauart
        .is_some_and(|b| !matches!(b, "auto" | "bruecke" | "tunnel"))
    {
        return Err("bauart: auto, bruecke or tunnel".into());
    }
    if c.portal
        .is_some_and(|p| !matches!(p, "auto" | "beton" | "naturstein"))
    {
        return Err("portal: auto, beton or naturstein".into());
    }
    let mut n = 0;
    for s in map.list_mut("segmente") {
        if !id(s).is_some_and(|i| ids.contains(&i)) {
            continue;
        }
        if let Some(name) = c.name {
            s["name"] = json!(name.chars().take(200).collect::<String>());
        }
        if let Some(name_en) = c.name_en {
            let clean: String = name_en.trim().chars().take(200).collect();
            if clean.is_empty() {
                if let Some(o) = s.as_object_mut() {
                    o.remove("name_en");
                }
            } else {
                s["name_en"] = json!(clean);
            }
        }
        if let Some(class) = c.class {
            if !matches!(kind(s), "strasse" | "parkweg") {
                return Err("rails and the old canal bridges have no street class".into());
            }
            s["class"] = json!(class);
            let path = PATHS.contains(&class);
            s["kind"] = json!(if path { "parkweg" } else { "strasse" });
        }
        let free = !hand(s);
        let o = s.as_object_mut().ok_or("broken segment")?;
        match c.bauart {
            Some("auto") => {
                o.remove("bauart");
            }
            Some(b) => {
                o.insert("bauart".into(), json!(b));
            }
            None => {}
        }
        match c.portal {
            Some("auto") => {
                o.remove("portal_stil");
            }
            Some(p) => {
                o.insert("portal_stil".into(), json!(p));
            }
            None => {}
        }
        if free && (c.class.is_some() || c.bauart.is_some()) {
            o.remove("profil"); // the game works it out again
        }
        n += 1;
    }
    if n == 0 {
        return Err("no such segment".into());
    }
    Ok(n)
}

#[cfg(test)]
mod name_tests {
    use super::*;
    use crate::street_add::{self, NewStreet};

    #[test]
    fn street_add_and_change_support_de_and_en_names_individually() {
        let mut m = Map::blank("test", [200.0, 200.0], 1, 2000.0);
        let added = street_add::add(
            &mut m,
            &NewStreet {
                pts: vec![[0.0, 0.0], [0.0, 50.0]],
                class: "MAIN".into(),
                kind: "strasse".into(),
                name: "Hafenstraße".into(),
                name_en: "Harbor Street".into(),
                bauart: None,
                rel: Vec::new(),
            },
        )
        .expect("add street");
        let seg_id = added.segments[0];
        assert_eq!(m.list("segmente")[0]["name"], "Hafenstraße");
        assert_eq!(m.list("segmente")[0]["name_en"], "Harbor Street");
        change(
            &mut m,
            &[seg_id],
            &Change {
                name_en: Some("Port Avenue"),
                ..Default::default()
            },
        )
        .expect("change name_en");
        assert_eq!(m.list("segmente")[0]["name"], "Hafenstraße");
        assert_eq!(m.list("segmente")[0]["name_en"], "Port Avenue");
    }
}

/// Where a moved node ended up.
pub struct Moved {
    pub node: i64,
    pub at: P,
    /// It joined a node or street there.
    pub joined: bool,
}

/// Moves node `nid` to `to`; the streets follow, their inner points in proportion. Near a node
/// or street at ground level it joins it (unless `join` is false).
pub fn move_node(map: &mut Map, nid: i64, to: P, join: bool) -> Result<Moved, String> {
    let nodes = node_index(map);
    if !nodes.contains_key(&nid) {
        return Err(format!("no node {nid}; see street_network"));
    }
    let ends = |s: &Value| ["a", "b"].map(|k| s[k].as_f64().unwrap_or(-1.0) as i64);
    let own: Vec<Value> = map
        .list("segmente")
        .iter()
        .filter(|s| ends(s).contains(&nid))
        .cloned()
        .collect();
    if own
        .iter()
        .any(|s| !matches!(kind(s), "strasse" | "parkweg"))
    {
        return Err("a node of rails or an old canal bridge cannot be moved".into());
    }
    let ids: Vec<i64> = own.iter().filter_map(id).collect();
    let (goal, at) = target(map, &ids, to, join && !own.iter().any(hand))?;
    for s in &own {
        let start = ends(s)[0] == nid;
        let line = polyline(s, &nodes);
        reshape(map, id(s).unwrap_or(-1), &line, start, at);
    }
    let y = map.ground(at[0], at[1]);
    let node = goal.unwrap_or(nid);
    if goal.is_some() {
        for s in map.list_mut("segmente") {
            for k in ["a", "b"] {
                if s[k].as_f64() == Some(nid as f64) {
                    s[k] = json!(node);
                }
            }
        }
        let loops: Vec<i64> = map
            .list("segmente")
            .iter()
            .filter(|s| s["a"].as_f64() == s["b"].as_f64())
            .filter(|s| s["points"].as_array().is_none_or(|p| p.len() < 2))
            .filter_map(id)
            .collect();
        remove(map, &loops);
    } else if let Some(n) = map
        .list_mut("knoten")
        .iter_mut()
        .find(|n| id(n) == Some(nid))
    {
        (n["x"], n["z"], n["y"]) = (json!(r3(at[0])), json!(r3(at[1])), json!(r2(y)));
    }
    Ok(Moved {
        node,
        at,
        joined: goal.is_some(),
    })
}

/// Node to join at `to` (a street there is split) and the final place.
fn target(map: &mut Map, own: &[i64], to: P, join: bool) -> Result<(Option<i64>, P), String> {
    if !join {
        return Ok((None, to));
    }
    let ground = Ground::of(map);
    let mut net = levels::network(map, &ground);
    net.retain(|l| !own.contains(&l.id));
    let Some((e, _)) = snap(map, &ground, &net, false, to, 0.0) else {
        return Ok((None, to));
    };
    let node = match (e.node, e.seg) {
        (Some(n), _) => n,
        (_, Some(seg)) => {
            let line = polyline_of(map, seg);
            let cut = [(geo::station(&line, e.p).0, e.p)];
            split(map, seg, &cut, &mut Added::default())?[0]
        }
        _ => return Ok((None, to)),
    };
    let at = node_index(map).get(&node).copied().unwrap_or(e.p);
    Ok((Some(node), at))
}

fn polyline_of(map: &Map, seg: i64) -> Vec<P> {
    let nodes = node_index(map);
    let s = map.list("segmente").iter().find(|s| id(s) == Some(seg));
    s.map(|s| polyline(s, &nodes)).unwrap_or_default()
}

/// Segment `sid` with its old `line` and one end moved to `to`.
fn reshape(map: &mut Map, sid: i64, line: &[P], start: bool, to: P) {
    if line.len() < 2 {
        return;
    }
    let total = geo::length(line).max(1e-3);
    let from = if start { line[0] } else { line[line.len() - 1] };
    let d = [to[0] - from[0], to[1] - from[1]];
    let mut run = 0.0;
    let mut out = Vec::new();
    for (i, p) in line.iter().enumerate() {
        if i > 0 {
            run += geo::dist(line[i - 1], *p);
        }
        let t = if start {
            1.0 - run / total
        } else {
            run / total
        };
        out.push([p[0] + d[0] * t, p[1] + d[1] * t]);
    }
    let scale = f64::from(geo::length(&out) / total);
    let inner: Vec<Value> = out[1..out.len() - 1]
        .iter()
        .map(|p| json!([r3(p[0]), r3(p[1]), r2(map.ground(p[0], p[1]))]))
        .collect();
    let list = map.list_mut("segmente");
    let Some(s) = list.iter_mut().find(|s| id(s) == Some(sid)) else {
        return;
    };
    s["points"] = json!(inner);
    let keep = hand(s);
    let o = s.as_object_mut().expect("segment");
    o.remove("trasse");
    if !keep {
        o.remove("profil");
    }
    // Heights set by hand stay, their stations stretch with the street.
    for e in o
        .get_mut("profil")
        .and_then(Value::as_array_mut)
        .into_iter()
        .flatten()
    {
        e[0] = json!(e[0].as_f64().unwrap_or(0.0) * scale);
    }
}
