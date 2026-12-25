//! Curves with an exact alignment, as the editor's curve tool builds them (`RoadCurveTool`):
//! a corner rounded with an arc between two transition curves, or an arc that continues a
//! street end tangentially. The geometry is the game's own (`alignment`).

use crate::alignment::design::{fillet, tangent_arc};
use crate::alignment::element::{Element, Pose, end, sample};
use crate::catalog::StreetClass;
use crate::geo::P;
use crate::levels::{self, Ground};
use crate::map::Map;
use crate::street_add::{self, Added, NewStreet};
use crate::street_snap::snap;
use crate::streets::{id, node_index, polyline};
use serde_json::{Value, json};
use std::f64::consts::PI;

/// Spacing of the points stored along the curve (m, `SegmentTrasse.STEP`).
const STEP: f64 = 2.0;
/// Free space between the inner sidewalk edge and the arc centre (m).
const INNER_SPACE: f32 = 2.0;

pub struct Curve {
    pub from: P,
    pub corner: Option<P>,
    pub to: P,
    /// Largest arc radius; 0 = as wide as the legs allow.
    pub r_max: f32,
}

/// Smallest radius of a curve for street class `c`.
pub fn min_radius(c: &StreetClass) -> f32 {
    c.min_radius
        .max(c.road_width * 0.5 + c.sidewalk + INNER_SPACE)
}

/// Builds curve `c` as street `st` (its points are replaced). Returns the smallest radius
/// (infinite for a straight) and whether the map keeps the exact alignment.
pub fn add(
    map: &mut Map,
    c: &Curve,
    mut st: NewStreet,
    need: f32,
) -> Result<(Added, f64, bool), String> {
    let lift = |i: usize| st.rel.get(i).copied().flatten().unwrap_or(0.0);
    let ground = Ground::of(map);
    let net = levels::network(map, &ground);
    // Ends move onto the street they join first, so that the alignment meets it exactly.
    let join = |p: P, y: f32| snap(map, &ground, &net, false, p, y).map(|e| e.0);
    let (first, last) = (join(c.from, lift(0)), join(c.to, lift(1)));
    let from = first.as_ref().map_or(c.from, |e| e.p);
    let to = last.as_ref().map_or(c.to, |e| e.p);
    let wide = |p: P| p.map(f64::from);
    let (h, els) = match c.corner {
        Some(k) => fillet(wide(from), wide(k), wide(to), f64::from(c.r_max))
            .map(|(h, _, els)| (h, els))
            .ok_or("no curve fits: the legs are too short or the corner folds back")?,
        None => {
            let h = first
                .and_then(|e| e.node)
                .and_then(|n| end_heading(map, n))
                .ok_or("without a corner the curve continues a street: 'from' must be the open end of exactly one street")?;
            let [x, z] = wide(from);
            (h, tangent_arc(Pose { x, z, h }, wide(to)))
        }
    };
    if els.is_empty() {
        return Err("no curve fits: 'to' lies behind the street end".into());
    }
    let r = radius(&els);
    if r < f64::from(need) - 1e-3 {
        return Err(format!(
            "curve too tight: radius {:.0} m, class {} needs at least {:.0} m",
            r.floor(),
            st.class,
            need.ceil()
        ));
    }
    let [x, z] = wide(from);
    let mut pts: Vec<P> = sample(Pose { x, z, h }, &els, STEP)
        .iter()
        .map(|p| [p.x as f32, p.z as f32])
        .collect();
    *pts.last_mut().ok_or("empty curve")? = to;
    if !st.rel.is_empty() {
        let ends = [st.rel[0], st.rel[1]];
        st.rel = vec![None; pts.len()];
        (st.rel[0], st.rel[pts.len() - 1]) = (ends[0], ends[1]);
    }
    st.pts = pts;
    let out = street_add::add(map, &st)?;
    // A curve split by junctions keeps its points only, as in the editor.
    let exact = out.segments.len() == 1;
    if exact
        && let Some(s) = map
            .list_mut("segmente")
            .iter_mut()
            .find(|s| id(s) == Some(out.segments[0]))
    {
        let el: Vec<Value> = els
            .iter()
            .map(|e| json!([e.turn, e.len, e.k0, e.k1]))
            .collect();
        s["trasse"] = json!({"h": h, "el": el});
    }
    Ok((out, r, exact))
}

fn radius(els: &[Element]) -> f64 {
    let k = els
        .iter()
        .flat_map(|e| [e.k0.abs(), e.k1.abs()])
        .fold(0.0, f64::max);
    1.0 / k
}

/// Heading that leaves street end `node` along its only street.
fn end_heading(map: &Map, node: i64) -> Option<f64> {
    let is = |s: &Value, k: &str| s[k].as_f64() == Some(node as f64);
    let mut own = map
        .list("segmente")
        .iter()
        .filter(|s| is(s, "a") || is(s, "b"));
    let seg = own.next()?;
    if own.next().is_some() {
        return None;
    }
    let at_b = is(seg, "b");
    if let Some((h, els)) = stored(seg) {
        let start = Pose { x: 0.0, z: 0.0, h };
        return Some(if at_b { end(start, &els).h } else { h + PI });
    }
    let line = polyline(seg, &node_index(map));
    let n = line.len();
    if n < 2 {
        return None;
    }
    let (p, q) = if at_b {
        (line[n - 2], line[n - 1])
    } else {
        (line[1], line[0])
    };
    Some(f64::from(q[1] - p[1]).atan2(f64::from(q[0] - p[0])))
}

fn stored(seg: &Value) -> Option<(f64, Vec<Element>)> {
    let t = seg.get("trasse")?;
    let els = t["el"].as_array()?.iter().map(|e| {
        let n = |i: usize| e.get(i).and_then(Value::as_f64);
        Some(Element {
            turn: n(0)?,
            len: n(1)?,
            k0: n(2)?,
            k1: n(3)?,
        })
    });
    Some((t["h"].as_f64()?, els.collect::<Option<Vec<_>>>()?))
}
