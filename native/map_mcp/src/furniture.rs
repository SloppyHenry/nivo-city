//! Street furniture (`strasse/…`) on the sidewalk, facing the roadway, with the rule of the
//! editor (`StreetFurnitureSnap`), and growth by rules (`greenery::scatter`).

use crate::catalog;
use crate::check::{self, house_polys};
use crate::geo::{self, P};
use crate::greenery::scatter::{Area, Ground, KINDS, scatter};
use crate::map::Map;
use crate::streets::{id, node_index, num, on_ground, polyline, r2};
use crate::water::grid::Grid;
use serde_json::{Value, json};
use std::collections::HashSet;

/// Most new plants of one call.
const MAX_PLANTS: usize = 20_000;

fn rule(k: &str, d: f32) -> f32 {
    catalog::get().num(&["furniture", k], d)
}

/// Distance from the centre line for `key` on a street (half width with sidewalk, roadway half).
fn offset(key: &str, half: f32, road: f32) -> f32 {
    let gap = rule("curb_gap", 0.6);
    if half - road < rule("min_walk", 1.0) {
        return half + gap;
    }
    let back = catalog::get().list_of(&["furniture", "back_row"]);
    if back.iter().any(|k| k == key) {
        half - gap
    } else {
        road + gap
    }
}

fn entry(key: &str, p: P, n: P) -> Value {
    let rot = n[0].atan2(n[1]).to_degrees().rem_euclid(360.0);
    json!({"key": key, "x": r2(p[0]), "z": r2(p[1]), "rot": r2(rot), "scale": 1.0})
}

type Bands = [(P, P, f32, f32)];

fn off_road(p: P, bands: &Bands) -> bool {
    bands
        .iter()
        .all(|(a, b, _, road)| geo::dist(geo::closest(p, *a, *b).0, p) >= *road)
}

/// One piece near `p`: on the sidewalk of the nearest street, else where it is asked for.
pub fn place(map: &mut Map, key: &str, p: P, rot: Option<f32>) -> Result<Value, String> {
    let bands = check::bands(map);
    let mut best: Option<(f32, Value, P)> = None;
    for (a, b, half, road) in &bands {
        let q = geo::closest(p, *a, *b).0;
        let d = geo::dist(q, p) - half;
        let l = geo::dist(*a, *b);
        if l < 0.01 || d > rule("reach", 4.0) || best.as_ref().is_some_and(|b| b.0 <= d) {
            continue;
        }
        let mut n = [-(b[1] - a[1]) / l, (b[0] - a[0]) / l];
        if (p[0] - q[0]) * n[0] + (p[1] - q[1]) * n[1] < 0.0 {
            n = [-n[0], -n[1]];
        }
        let o = offset(key, *half, *road);
        let at = [q[0] + n[0] * o, q[1] + n[1] * o];
        best = Some((d, entry(key, at, n), at));
    }
    let (mut e, at) = match best {
        Some((_, e, at)) => (e, at),
        None => (entry(key, p, [0.0, 1.0]), p),
    };
    if !off_road(at, &bands) {
        return Err(format!(
            "{key} at ({}, {}) would stand on a roadway",
            p[0], p[1]
        ));
    }
    if let Some(r) = rot {
        e["rot"] = json!(r2(r.rem_euclid(360.0)));
    }
    map.sub_mut("gruen", "objekte").push(e.clone());
    Ok(e)
}

pub struct Along<'a> {
    pub key: &'a str,
    pub segments: Option<Vec<i64>>,
    pub spacing: f32,
    pub sides: Vec<f32>,
    pub end_clear: f32,
    pub max: usize,
}

/// A row of `key` along the streets, every `spacing` m; the number placed.
pub fn along(map: &mut Map, al: &Along) -> usize {
    let cat = catalog::get();
    let nodes = node_index(map);
    let bands = check::bands(map);
    let houses = house_polys(map);
    let mut out = Vec::new();
    for s in map.list("segmente") {
        let wanted = |l: &Vec<i64>| id(s).is_some_and(|i| l.contains(&i));
        if s["kind"] != json!("strasse")
            || s.get("bauart").is_some()
            || !al.segments.as_ref().is_none_or(wanted)
        {
            continue;
        }
        let line = polyline(s, &nodes);
        let total = geo::length(&line);
        let o = offset(al.key, cat.band_half(s), cat.width_of(s) * 0.5);
        for (k, side) in al.sides.iter().enumerate() {
            // The two sides alternate.
            let mut t = al.end_clear + al.spacing * 0.5 * k as f32;
            while t <= total - al.end_clear && out.len() < al.max {
                let (q, d) = geo::at(&line, t);
                let n = [-d[1] * side, d[0] * side];
                let at = [q[0] + n[0] * o, q[1] + n[1] * o];
                let wet = map.terrain.is_some() && map.ground(at[0], at[1]) < -0.4;
                if !wet
                    && on_ground(map, s, t, q)
                    && off_road(at, &bands)
                    && !houses.iter().any(|(_, h)| geo::inside(h, at))
                {
                    out.push(entry(al.key, at, n));
                }
                t += al.spacing;
            }
        }
    }
    let n = out.len();
    map.sub_mut("gruen", "objekte").extend(out);
    n
}

/// Growth brush: forest, meadow, bushes, rock and reed by slope, height and distance to water.
pub fn grow(map: &mut Map, area: Area, density: f32, preset: &str) -> Result<usize, String> {
    let g = &catalog::get().raw["growth"];
    let mix = g["mixes"][preset]
        .as_array()
        .ok_or(format!("unknown preset {preset}: park, wald or wiese"))?;
    let mut m = [0.0f32; KINDS];
    for (k, v) in mix.iter().take(KINDS).enumerate() {
        m[k] = v.as_f64().unwrap_or(0.0) as f32;
    }
    let canal = map.canal();
    let water = map.terrain_mut(crate::sculpt::margin())?.water_view(canal);
    let margin = g["margin"].as_f64().unwrap_or(1.5) as f32;
    let mut stop: Vec<Vec<P>> = house_polys(map).into_iter().map(|h| h.1.to_vec()).collect();
    stop.extend(no_go(map));
    let bands = check::bands(map);
    let blocked = |x: f32, z: f32| {
        let p = [x, z];
        stop.iter().any(|q| geo::inside(q, p))
            || bands
                .iter()
                .any(|(a, b, h, _)| geo::dist(geo::closest(p, *a, *b).0, p) < h + margin)
    };
    let dist = |x: f32, z: f32| shore_distance(&water, x, z);
    let t = map.terrain.as_ref().expect("terrain");
    // The rules take ground just above the sea for wet; here the water itself decides, so
    // that a flat map at height 0 grows too.
    let lifted: Vec<f32> = t.heights.iter().map(|h| h + 0.6).collect();
    let grid = Grid {
        heights: &lifted,
        ..t.grid()
    };
    let seed = g["seed"].as_u64().unwrap_or(1) as u32;
    let ground = Ground {
        grid,
        water: &dist,
        blocked: &blocked,
    };
    let spots = scatter(&ground, area, density, &m, seed);
    let spot = |p: P| ((p[0] * 10.0).round() as i64, (p[1] * 10.0).round() as i64);
    let mut have: HashSet<(i64, i64)> = map
        .sub("gruen", "objekte")
        .iter()
        .map(|o| spot([num(o, "x"), num(o, "z")]))
        .collect();
    let mut new = Vec::new();
    for (x, z, kind) in spots {
        // As it is stored: rounding twice would miss plants that stand here already.
        let key = spot([r2(x) as f32, r2(z) as f32]);
        if new.len() < MAX_PLANTS && have.insert(key) {
            new.push(plant(&g["species"][kind], [x, z], key));
        }
    }
    let n = new.len();
    map.sub_mut("gruen", "objekte").extend(new);
    Ok(n)
}

fn plant(species: &Value, p: P, spot: (i64, i64)) -> Value {
    let mut h =
        (spot.0 as u32).wrapping_mul(0x9E37_79B1) ^ (spot.1 as u32).wrapping_mul(0x85EB_CA77);
    h = (h ^ (h >> 15)).wrapping_mul(0x2C1B_3C6D);
    h ^= h >> 13;
    let n = species.as_array().map_or(1, Vec::len).max(1);
    json!({"key": species[h as usize % n], "x": r2(p[0]), "z": r2(p[1]),
        "rot": f64::from(h % 3600) / 10.0,
        "scale": 0.8 + f64::from((h >> 12) % 400) / 1000.0})
}

/// Distance to the nearest water up to 8 m (the rules look no further), then "far".
fn shore_distance(w: &crate::map_check::water::Water, x: f32, z: f32) -> f32 {
    if w.is_water(x, z) {
        return 0.0;
    }
    for r in [1.0f32, 2.0, 3.0, 4.5, 6.0, 8.0] {
        for k in 0..12 {
            let (s, c) = (k as f32 * std::f32::consts::TAU / 12.0).sin_cos();
            if w.is_water(x + c * r, z + s * r) {
                return r;
            }
        }
    }
    1.0e6
}

/// Polygons of the no-go areas (`sperrzone`).
pub fn no_go(map: &Map) -> Vec<Vec<P>> {
    map.list("orte")
        .iter()
        .filter(|o| o.get("art").and_then(Value::as_str) == Some("sperrzone"))
        .map(|o| crate::pack::poly(o.get("punkte")))
        .collect()
}
