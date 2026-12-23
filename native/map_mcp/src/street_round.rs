//! Roundabouts: a round square (`plaetze`, kind `bw` with equal axes) whose street ends the
//! game links to a one-way ring (`LaneLinks`). The streets end at its rim.

use crate::catalog;
use crate::check::house_polys;
use crate::geo::{self, P};
use crate::map::Map;
use crate::sculpt::{for_cells, refit_streets};
use crate::street_add::Added;
use crate::street_split::split;
use crate::streets::{id, node_index, num, on_ground, polyline, r2, remove};
use serde_json::{Value, json};

/// Ground around the roundabout blends back to the hillside over this width (m).
const BLEND: f32 = 14.0;
/// Radius of the planted middle (m); the lanes run outside of it (0.62 of the radius).
const ISLAND: f32 = 3.2;

/// Builds a roundabout of radius `r` at `c`, usually on a junction. Needs two streets.
pub fn add(map: &mut Map, c: P, r: f32, name: &str) -> Result<Value, String> {
    for p in map.list("plaetze") {
        let reach = num(p, "radius").max(num(p, "rx")).max(num(p, "ry"));
        if geo::dist([num(p, "x"), num(p, "z")], c) < reach + r + 10.0 {
            return Err("too close to another square or roundabout".into());
        }
    }
    let near = |q: &[P; 4]| geo::inside(q, c) || geo::poly_near_seg(q, c, c, r + 4.0);
    let all = house_polys(map);
    let way: Vec<usize> = (0..all.len()).filter(|i| near(&all[*i].1)).collect();
    if !way.is_empty() {
        return Err(format!(
            "houses {way:?} (index) stand in the way; move or remove them first"
        ));
    }
    let mut out = Added::default();
    for (seg, cuts) in rim_cuts(map, c, r)? {
        split(map, seg, &cuts, &mut out)?;
    }
    let nodes = node_index(map);
    let inside = |s: &&Value| {
        let l = polyline(s, &nodes);
        l.len() > 1 && geo::dist(geo::at(&l, geo::length(&l) * 0.5).0, c) < r - 0.2
    };
    let gone: Vec<i64> = map
        .list("segmente")
        .iter()
        .filter(inside)
        .filter_map(id)
        .collect();
    remove(map, &gone);
    let arms = map
        .list("knoten")
        .iter()
        .filter(|n| (geo::dist([num(n, "x"), num(n, "z")], c) - r).abs() < 2.5)
        .count();
    if arms < 2 {
        return Err("a roundabout needs at least two street arms; put it on a junction".into());
    }
    flatten(map, c, r);
    map.list_mut("plaetze").push(json!({
        "name": name, "x": r2(c[0]), "z": r2(c[1]), "kind": "bw", "radius": 0.0,
        "rx": f64::from(r), "ry": f64::from(r), "angle_deg": 0.0,
    }));
    plant_island(map, c);
    Ok(json!({"arms": arms, "removed_segments": gone.len()}))
}

/// A tree with a ring of bushes in the middle, so that it reads as a roundabout.
fn plant_island(map: &mut Map, c: P) {
    let species = &catalog::get().raw["growth"]["species"];
    let mut put = |key: &Value, p: P, scale: f64| {
        if key.is_string() {
            map.sub_mut("gruen", "objekte").push(json!({
                "key": key, "x": r2(p[0]), "z": r2(p[1]), "rot": 0.0, "scale": scale,
            }));
        }
    };
    put(&species[0][0], c, 1.0);
    for i in 0..7u8 {
        let (s, k) = (f32::from(i) * std::f32::consts::TAU / 7.0).sin_cos();
        let r = ISLAND - 0.4;
        put(&species[2][0], [c[0] + k * r, c[1] + s * r], 0.9);
    }
}

type Cuts = Vec<(f32, P)>;

/// Where the streets cross the rim; refuses what cannot end there.
fn rim_cuts(map: &Map, c: P, r: f32) -> Result<Vec<(i64, Cuts)>, String> {
    let nodes = node_index(map);
    let mut all = Vec::new();
    for s in map.list("segmente") {
        let line = polyline(s, &nodes);
        let touches = line
            .windows(2)
            .any(|w| geo::dist(geo::closest(c, w[0], w[1]).0, c) < r);
        if !touches {
            continue;
        }
        if s["kind"] != json!("strasse") || s.get("bauart").is_some() || !flat(map, s, &line, c, r)
        {
            let sid = id(s).unwrap_or(-1);
            return Err(format!(
                "segment {sid} is no street on the ground there; only those can meet in a roundabout"
            ));
        }
        let mut cuts = Vec::new();
        let mut run = 0.0;
        for w in line.windows(2) {
            let l = geo::dist(w[0], w[1]);
            cuts.extend(
                crossings(w[0], w[1], c, r).map(|t| (run + l * t, geo::lerp(w[0], w[1], t))),
            );
            run += l;
        }
        all.push((id(s).ok_or("segment without id")?, cuts));
    }
    Ok(all)
}

/// true if the street lies on the ground wherever it is within the roundabout.
fn flat(map: &Map, s: &Value, line: &[P], c: P, r: f32) -> bool {
    let n = (geo::length(line) / 2.0).ceil() as usize;
    (0..=n).all(|k| {
        let at = k as f32 * 2.0;
        let (p, _) = geo::at(line, at);
        geo::dist(p, c) > r + 2.0 || on_ground(map, s, at.min(geo::length(line)), p)
    })
}

/// Parameters 0..1 where a-b crosses the circle.
fn crossings(a: P, b: P, c: P, r: f32) -> impl Iterator<Item = f32> {
    let (d, f) = ([b[0] - a[0], b[1] - a[1]], [a[0] - c[0], a[1] - c[1]]);
    let qa = (d[0] * d[0] + d[1] * d[1]).max(1e-9);
    let qb = 2.0 * (f[0] * d[0] + f[1] * d[1]);
    let disc = qb * qb - 4.0 * qa * (f[0] * f[0] + f[1] * f[1] - r * r);
    let sq = disc.max(0.0).sqrt();
    [(-qb - sq) / (2.0 * qa), (-qb + sq) / (2.0 * qa)]
        .into_iter()
        .filter(move |t| disc > 0.0 && *t > 0.0 && *t < 1.0)
}

/// The square is flat: the ground takes the height of its middle.
fn flatten(map: &mut Map, c: P, r: f32) {
    let y = map.ground(c[0], c[1]);
    let Some(t) = map.terrain.as_mut() else {
        return;
    };
    let frame = t.clone_frame();
    let out = r + frame.cell + BLEND;
    let hs = &mut t.heights;
    for_cells(
        &frame,
        [c[0] - out, c[1] - out, c[0] + out, c[1] + out],
        |i, p| {
            let w = ((out - geo::dist(p, c)) / BLEND).clamp(0.0, 1.0);
            hs[i] += (y - hs[i]) * w;
        },
    );
    refit_streets(map);
}

/// Removes roundabouts and squares within `r` m of `p`; their number.
pub fn remove_at(map: &mut Map, p: P, r: f32) -> usize {
    let hit = |q: &Value| geo::dist([num(q, "x"), num(q, "z")], p) <= r.max(num(q, "rx"));
    let list = map.list_mut("plaetze");
    let gone: Vec<P> = list
        .iter()
        .filter(|q| hit(q))
        .map(|q| [num(q, "x"), num(q, "z")])
        .collect();
    list.retain(|q| !hit(q));
    if !gone.is_empty() {
        map.sub_mut("gruen", "objekte").retain(|o| {
            let at = [num(o, "x"), num(o, "z")];
            gone.iter().all(|c| geo::dist(at, *c) > ISLAND)
        });
    }
    gone.len()
}
