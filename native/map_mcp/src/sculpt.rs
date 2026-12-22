//! Terrain edits: the game's landscape generator (`landscape::generate::run`, same Rust
//! code as the editor's "Landschaft erzeugen"), brushes from `terrain_tools`, sea cells,
//! rivers (`water::river::build`) and lakes. Cells under streets stay as they are, like the
//! editor's terrain brush.

use crate::catalog;
use crate::check;
use crate::geo::{self, P};
use crate::landscape::{generate, params::Params};
use crate::map::Map;
use crate::terrain::Terrain;
use crate::terrain_tools::grid::{falloff, free};
use crate::terrain_tools::kernels;
use serde_json::{Value, json};

/// Margin of the terrain grid around the bounds (`MapTemplates.MARGIN`).
pub fn margin() -> f32 {
    catalog::get().num(&["terrain", "margin"], 400.0)
}

/// 1 = street, 2 = house per cell (`keep` of the generator, `locked` of the brushes).
pub fn keep_mask(map: &Map, t: &Terrain) -> Vec<u8> {
    let mut keep = vec![0u8; t.cols * t.rows];
    let reach = t.cell * 0.75;
    for (a, b, half, _) in check::bands(map) {
        let (x0, z0) = (a[0].min(b[0]) - half - reach, a[1].min(b[1]) - half - reach);
        let (x1, z1) = (a[0].max(b[0]) + half + reach, a[1].max(b[1]) + half + reach);
        for_cells(t, [x0, z0, x1, z1], |i, c| {
            if geo::dist(geo::closest(c, a, b).0, c) <= half + reach {
                keep[i] |= 1;
            }
        });
    }
    for (_, poly) in check::house_polys(map) {
        let xs = poly.iter().map(|p| p[0]);
        let zs = poly.iter().map(|p| p[1]);
        let r = [
            xs.clone().fold(f32::MAX, f32::min),
            zs.clone().fold(f32::MAX, f32::min),
            xs.fold(f32::MIN, f32::max),
            zs.fold(f32::MIN, f32::max),
        ];
        for_cells(t, r, |i, c| {
            if geo::inside(&poly, c) {
                keep[i] |= 2;
            }
        });
    }
    keep
}

fn for_cells(t: &Terrain, r: [f32; 4], mut f: impl FnMut(usize, P)) {
    let cx0 = (((r[0] - t.ox) / t.cell).floor().max(0.0)) as usize;
    let cz0 = (((r[1] - t.oz) / t.cell).floor().max(0.0)) as usize;
    let cx1 = (((r[2] - t.ox) / t.cell).ceil().max(0.0) as usize).min(t.cols);
    let cz1 = (((r[3] - t.oz) / t.cell).ceil().max(0.0) as usize).min(t.rows);
    for cz in cz0..cz1 {
        for cx in cx0..cx1 {
            let i = cz * t.cols + cx;
            let c = t.center(i);
            f(i, [c.0, c.1]);
        }
    }
}

/// Generator settings like `LandscapeParams.complete` + `pack`; `d` holds `vorlage`,
/// `seed` and slider keys (`relief`, `rauheit`, `huegel`, `taeler`, `fluss`, `meer`,
/// `stadt`, `terrassen`, `erosion`).
pub fn params(d: &Value, center: P) -> Result<Params, String> {
    let land = &catalog::get().raw["landscape"];
    let tpl = d
        .get("vorlage")
        .and_then(Value::as_i64)
        .unwrap_or(land["default_template"].as_i64().unwrap_or(3));
    let presets = land["presets"]
        .as_array()
        .ok_or("catalog: landscape presets missing")?;
    let tpl = tpl.clamp(0, presets.len() as i64 - 1);
    let mut vals = presets[tpl as usize].clone();
    for sl in land["sliders"].as_array().into_iter().flatten() {
        let key = sl["key"].as_str().unwrap_or("");
        if let Some(v) = d.get(key).and_then(Value::as_f64) {
            let (lo, hi) = (
                sl["min"].as_f64().unwrap_or(0.0),
                sl["max"].as_f64().unwrap_or(1.5),
            );
            vals[key] = json!(v.clamp(lo, hi));
        }
    }
    let g = |k: &str| vals[k].as_f64().unwrap_or(0.0) as f32;
    let seed = d.get("seed").and_then(Value::as_i64).unwrap_or(1).max(0) as f32;
    Ok(Params::from_slice(&[
        seed,
        tpl as f32,
        g("relief"),
        g("rauheit"),
        g("huegel"),
        g("taeler"),
        g("fluss"),
        g("meer"),
        g("stadt"),
        g("terrassen"),
        g("erosion"),
        center[0],
        center[1],
    ]))
}

/// Generates the whole terrain (keeps the height under streets and houses).
pub fn generate(map: &mut Map, d: &Value) -> Result<Value, String> {
    let m = margin();
    map.terrain_mut(m)?;
    let mut t = map.terrain.take().expect("terrain");
    let keep = keep_mask(map, &t);
    let center = [
        t.ox + t.cols as f32 * t.cell * 0.5,
        t.oz + t.rows as f32 * t.cell * 0.5,
    ];
    let p = params(d, center)?;
    let (h, out) = generate::run(&t.field(), &p, &keep, &t.heights);
    t.heights = h;
    t.water = out.water;
    t.soil = out.soil;
    t.rivers = out.rivers.into_iter().map(|(r, _)| r).collect();
    t.lakes = out
        .lakes
        .iter()
        .map(|l| ([l.seed.0, l.seed.1], l.level))
        .collect();
    let info = json!({"rivers": t.rivers.len(), "lakes": t.lakes.len(),
        "min_height": t.heights.iter().copied().fold(f32::MAX, f32::min),
        "max_height": t.heights.iter().copied().fold(f32::MIN, f32::max)});
    map.terrain = Some(t);
    refit_streets(map);
    Ok(info)
}

/// After a terrain change: profiles not set by hand are dropped (the game recomputes them),
/// node and point heights follow the ground.
pub fn refit_streets(map: &mut Map) {
    let ground: Vec<(usize, f32)> = map
        .list("knoten")
        .iter()
        .enumerate()
        .map(|(i, n)| (i, map.ground(num(n, "x"), num(n, "z"))))
        .collect();
    let hand: std::collections::HashSet<i64> = map
        .list("segmente")
        .iter()
        .filter(|s| s.get("profil_hand").and_then(Value::as_bool) == Some(true))
        .flat_map(|s| ["a", "b"].map(|k| s[k].as_f64().unwrap_or(-1.0) as i64))
        .collect();
    for (i, y) in ground {
        let n = &mut map.list_mut("knoten")[i];
        if !hand.contains(&(n["id"].as_f64().unwrap_or(-1.0) as i64)) {
            n["y"] = json!(crate::streets::r2(y));
        }
    }
    let t = map.terrain.clone();
    for s in map.list_mut("segmente") {
        if s.get("profil_hand").and_then(Value::as_bool) == Some(true) {
            continue;
        }
        if let Some(o) = s.as_object_mut() {
            o.remove("profil");
        }
        for p in s
            .get_mut("points")
            .and_then(Value::as_array_mut)
            .into_iter()
            .flatten()
        {
            if let (Some(t), Some(arr)) = (&t, p.as_array_mut()) {
                let (x, z) = (
                    arr[0].as_f64().unwrap_or(0.0) as f32,
                    arr[1].as_f64().unwrap_or(0.0) as f32,
                );
                arr.truncate(2);
                arr.push(json!(crate::streets::r2(t.height_at(x, z))));
            }
        }
    }
}

fn num(v: &Value, k: &str) -> f32 {
    v.get(k).and_then(Value::as_f64).unwrap_or(0.0) as f32
}

pub enum Brush {
    Raise(f32),
    Flatten(f32),
    Smooth,
    Ramp { from: f32, to: f32 },
}

/// One brush stroke along `pts` (a single point for a dab).
pub fn brush(
    map: &mut Map,
    pts: &[P],
    radius: f32,
    strength: f32,
    op: Brush,
) -> Result<usize, String> {
    map.terrain_mut(margin())?;
    let mut t = map.terrain.take().expect("terrain");
    let locked = keep_mask(map, &t);
    let f = t.field();
    let mut touched = 0;
    if let Brush::Ramp { from, to } = op {
        let (a, b) = (pts[0], *pts.last().expect("points"));
        kernels::slope(
            &mut t.heights,
            &f,
            &locked,
            (a[0], a[1]),
            (b[0], b[1]),
            from,
            to,
            radius,
            strength,
        );
        touched = 1;
    }
    let step = (radius * 0.5).max(t.cell);
    let mut dabs: Vec<P> = vec![pts[0]];
    for w in pts.windows(2) {
        let n = (geo::dist(w[0], w[1]) / step).ceil().max(1.0) as usize;
        dabs.extend((1..=n).map(|k| geo::lerp(w[0], w[1], k as f32 / n as f32)));
    }
    let frame = t.clone_frame();
    for p in dabs {
        match op {
            Brush::Smooth => {
                kernels::smooth(&mut t.heights, &f, &locked, (p[0], p[1]), radius, strength)
            }
            Brush::Raise(_) | Brush::Flatten(_) => {
                let r = [p[0] - radius, p[1] - radius, p[0] + radius, p[1] + radius];
                let hs = &mut t.heights;
                for_cells_raw(&frame, r, |i, c| {
                    let w = falloff(geo::dist(c, p), radius, 0.5) * strength.clamp(0.0, 1.0);
                    if w <= 0.0 || !free(&locked, i) {
                        return;
                    }
                    hs[i] = match op {
                        Brush::Raise(d) => hs[i] + d * w,
                        Brush::Flatten(y) => hs[i] + (y - hs[i]) * w,
                        _ => hs[i],
                    }
                    .clamp(f.lo, f.hi);
                    touched += 1;
                });
            }
            Brush::Ramp { .. } => {}
        }
    }
    map.terrain = Some(t);
    refit_streets(map);
    Ok(touched)
}

/// Frame-only copy of the grid (no cell data) for cell loops while heights are borrowed.
impl Terrain {
    pub fn clone_frame(&self) -> Terrain {
        Terrain {
            heights: Vec::new(),
            water: Vec::new(),
            soil: Vec::new(),
            rivers: Vec::new(),
            lakes: Vec::new(),
            rest: Default::default(),
            ..*self
        }
    }
}

fn for_cells_raw(t: &Terrain, r: [f32; 4], f: impl FnMut(usize, P)) {
    for_cells(t, r, f)
}
