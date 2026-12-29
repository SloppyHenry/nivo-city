//! Drawing a street: ends snap to nodes or streets nearby, crossings at the same height
//! become junctions (both streets are split there), crossings at least 5 m apart in height
//! pass over or under. Heights come from [`street_line`].

use crate::geo::{self, P};
use crate::levels::{self, Ground, Line};
use crate::map::Map;
use crate::street_line::{self, Request, Shape};
use crate::street_snap::{passes, snap};
use crate::street_split::split;
use crate::streets::{next_id, r2, r3};
use serde_json::{Value, json};
use std::collections::{BTreeMap, HashMap};

/// Ends closer than this to a node or street join it (m).
pub const SNAP: f32 = 4.0;
/// Junctions closer than this along a street merge (m).
pub const MERGE: f32 = 2.0;

pub struct NewStreet {
    pub pts: Vec<P>,
    pub class: String,
    pub kind: String,
    pub name: String,
    pub name_en: String,
    /// `bruecke` / `tunnel` or None (automatic).
    pub bauart: Option<String>,
    /// Height above (+) or below (-) the terrain per point; None = no height given there.
    pub rel: Vec<Option<f32>>,
}

#[derive(Default)]
pub struct Added {
    pub segments: Vec<i64>,
    pub nodes: Vec<i64>,
    pub junctions: usize,
    pub over: usize,
    pub grade: f32,
    /// Metres on the ground, on embankments or in cuts, as bridge, as tunnel.
    pub kinds: [f32; 4],
    pub warnings: Vec<String>,
}

/// A place where the new street gets an existing node or splits a segment.
pub struct Event {
    pub s: f32,
    pub p: P,
    pub seg: Option<i64>,
    pub node: Option<i64>,
}

pub fn add(map: &mut Map, st: &NewStreet) -> Result<Added, String> {
    if st.pts.len() < 2 || geo::length(&st.pts) < 1.0 {
        return Err("a street needs at least two points and 1 m length".into());
    }
    let ground = Ground::of(map);
    let net = levels::network(map, &ground);
    let mut pts = st.pts.clone();
    let look = json!({"class": st.class, "kind": st.kind});
    let rail = levels::is_rail(&look);
    let n = pts.len() - 1;
    let lift = |i: usize| st.rel.get(i).copied().flatten().unwrap_or(0.0);
    let join = |i: usize| snap(map, &ground, &net, rail, pts[i], lift(i));
    let ends = [join(0), join(n)];
    for (i, e) in [(0, &ends[0]), (n, &ends[1])] {
        if let Some(e) = e {
            pts[i] = e.0.p;
        }
    }
    let total = geo::length(&pts);
    if total < MERGE {
        return Err("both ends join the same place".into());
    }
    let shape = street_line::shape(
        &ground,
        &net,
        &Request {
            pts: &pts,
            rel: &st.rel,
            joined: [ends[0].as_ref().map(|e| e.1), ends[1].as_ref().map(|e| e.1)],
            forced: levels::forced(st.bauart.as_deref()),
            apart: passes(&ground, &net, pts[0], lift(0)) || passes(&ground, &net, pts[n], lift(n)),
            rail,
            rules: levels::rules(map, &look),
        },
    )?;
    let mut out = report(&shape);
    let [first, last] = ends;
    let mut ev: Vec<Event> = first.map(|e| e.0).into_iter().collect();
    ev.extend(shape.meets.iter().map(|m| Event {
        s: m.s,
        p: m.p,
        seg: Some(m.seg),
        node: None,
    }));
    ev.extend(last.map(|e| Event { s: total, ..e.0 }));
    let ev = merge(ev, total);
    let chain = chain(map, &net, &shape, &pts, ev, &mut out)?;
    for w in chain.windows(2) {
        if w[0].1 != w[1].1 {
            out.segments.push(piece(map, st, &shape, &pts, w[0], w[1]));
        }
    }
    Ok(out)
}

fn report(shape: &Shape) -> Added {
    let mut out = Added {
        over: shape.over,
        grade: shape.grade,
        ..Default::default()
    };
    for (a, b, k) in &shape.kinds {
        out.kinds[usize::from(*k).min(3)] += b - a;
    }
    out.warnings.extend(shape.warning.clone());
    out
}

/// Drops events next to an earlier one; the last end always stays.
fn merge(ev: Vec<Event>, total: f32) -> Vec<Event> {
    let mut out: Vec<Event> = Vec::new();
    for e in ev {
        match out.last() {
            Some(l) if e.s - l.s < MERGE && e.s < total => {}
            Some(l) if e.s - l.s < MERGE && l.s > 0.0 => {
                out.pop();
                out.push(e);
            }
            _ => out.push(e),
        }
    }
    out
}

/// Nodes along the new street as (station, id); splits the streets it meets.
fn chain(
    map: &mut Map,
    net: &[Line],
    shape: &Shape,
    pts: &[P],
    mut ev: Vec<Event>,
    out: &mut Added,
) -> Result<Vec<(f32, i64)>, String> {
    let lines: HashMap<i64, Vec<P>> = net.iter().map(|l| (l.id, l.xz())).collect();
    let mut by_seg: BTreeMap<i64, Vec<usize>> = BTreeMap::new();
    for (i, e) in ev.iter().enumerate() {
        if let Some(seg) = e.seg {
            by_seg.entry(seg).or_default().push(i);
        }
    }
    for (seg, idx) in by_seg {
        let cuts: Vec<(f32, P)> = idx
            .iter()
            .map(|&i| (geo::station(&lines[&seg], ev[i].p).0, ev[i].p))
            .collect();
        for (&i, nid) in idx.iter().zip(split(map, seg, &cuts, out)?) {
            ev[i].node = Some(nid);
        }
    }
    out.junctions = ev.len();
    let total = geo::length(pts);
    let mut chain: Vec<(f32, i64)> = ev.iter().map(|e| (e.s, e.node.expect("node"))).collect();
    if chain.first().is_none_or(|c| c.0 > MERGE) {
        let y = street_line::height_at(&shape.pts, 0.0);
        chain.insert(0, (0.0, new_node(map, pts[0], y, out)));
    }
    if chain.last().is_none_or(|c| total - c.0 > MERGE) {
        let y = street_line::height_at(&shape.pts, total);
        chain.push((total, new_node(map, pts[pts.len() - 1], y, out)));
    }
    Ok(chain)
}

pub fn new_node(map: &mut Map, p: P, y: f32, out: &mut Added) -> i64 {
    let nid = next_id(map.list("knoten"));
    map.list_mut("knoten")
        .push(json!({"id": nid, "x": r3(p[0]), "z": r3(p[1]), "y": r2(y)}));
    out.nodes.push(nid);
    nid
}

/// New segment between the chain entries `a` and `b` (station, node id).
fn piece(
    map: &mut Map,
    st: &NewStreet,
    shape: &Shape,
    pts: &[P],
    a: (f32, i64),
    b: (f32, i64),
) -> i64 {
    let y = |s: f32| street_line::height_at(&shape.pts, s);
    let mut acc = 0.0;
    let mut inner = Vec::new();
    for w in pts.windows(2) {
        acc += geo::dist(w[0], w[1]);
        if acc > a.0 + 0.5 && acc < b.0 - 0.5 {
            inner.push(json!([r3(w[1][0]), r3(w[1][1]), r2(y(acc))]));
        }
    }
    let sid = next_id(map.list("segmente"));
    let mut seg = json!({
        "id": sid, "a": a.1, "b": b.1,
        "class": if st.kind == "gleis" { "" } else { st.class.as_str() },
        "kind": st.kind, "name": st.name, "points": inner,
    });
    if !st.name_en.is_empty() {
        seg["name_en"] = json!(st.name_en);
    }
    if let Some(k) = &st.bauart {
        seg["bauart"] = json!(k);
    }
    if shape.store {
        seg["profil"] = profile(shape, a.0, b.0);
        if shape.hand {
            seg["profil_hand"] = json!(true);
        }
    }
    map.list_mut("segmente").push(seg);
    sid
}

/// `profil` of the part between two stations.
fn profile(shape: &Shape, a: f32, b: f32) -> Value {
    let y = |s: f32| r3(street_line::height_at(&shape.pts, s));
    let mut out = vec![json!([0.0, y(a)])];
    let mut acc = 0.0;
    for w in shape.pts.windows(2) {
        acc += (w[1][0] - w[0][0]).hypot(w[1][2] - w[0][2]);
        if acc > a + 0.05 && acc < b - 0.05 {
            out.push(json!([r3(acc - a), r3(w[1][1])]));
        }
    }
    out.push(json!([r3(b - a), y(b)]));
    Value::Array(out)
}
