//! Water structures (`gelaende.wasserbau`): shore wall, quay, harbour basin, dam and
//! waterfalls, with the rules of the editor (`WorksBuild`). They stay in file form in
//! [`Terrain::rest`]; the game shapes the ground from them.

use crate::geo::{self, P};
use crate::map::Map;
use crate::map_check::water::Water;
use crate::sculpt::margin;
use crate::streets::{num, r2, r3};
use crate::terrain::{LAKE_CELLS, Terrain};
use crate::water::works::{dam, falls};
use serde_json::{Value, json};

const KEY: &str = "wasserbau";
/// Drop from which a river step is drawn as a waterfall (`WaterWorks.STEP`).
const STEP: f32 = 3.0;
const MAX_WORKS: usize = 256;
const SEA: f32 = -0.4;
/// Probe distance for water next to a wall or basin edge (m).
const PROBE: f32 = 8.0;
/// Reach of a waterfall beyond the half width of the river (m).
const FALL_PICK: f32 = 12.0;

fn works(t: &Terrain) -> &[Value] {
    t.rest
        .get(KEY)
        .and_then(|w| w.get("bauwerke"))
        .and_then(Value::as_array)
        .map_or(&[], Vec::as_slice)
}

fn is(w: &Value, kind: &str) -> bool {
    w.get("art").and_then(Value::as_str) == Some(kind)
}

fn line(w: &Value) -> Vec<P> {
    crate::pack::poly(w.get("punkte"))
}

/// Cells and level of the harbour basins and dam lakes.
pub fn lakes(t: &Terrain) -> Vec<(Vec<i32>, f32)> {
    let mut out = Vec::new();
    for w in works(t) {
        let pts = line(w);
        if is(w, "becken") {
            let hit = |i: &usize| {
                let c = t.center(*i);
                geo::inside(&pts, [c.0, c.1])
            };
            let cells = (0..t.cols * t.rows).filter(hit).map(|i| i as i32);
            out.push((cells.collect(), num(w, "pegel")));
        } else if is(w, "staumauer") && pts.len() == 2 {
            out.push(dam_lake(t, &pts, num(w, "krone"), num(w, "pegel")));
        }
    }
    out
}

/// Cells of the harbour basins and the height of their floor.
pub fn floors(t: &Terrain) -> Vec<(Vec<i32>, f32)> {
    let deep = works(t).iter().filter(|w| is(w, "becken"));
    let floor = deep.map(|w| num(w, "pegel") - num(w, "tiefe"));
    // `lakes` lists the basins in the same order, dams among them.
    let kinds = works(t)
        .iter()
        .filter(|w| is(w, "becken") || is(w, "staumauer"));
    let cells = lakes(t).into_iter().zip(kinds);
    let basins = cells.filter(|(_, w)| is(w, "becken")).map(|(l, _)| l.0);
    basins.zip(floor).collect()
}

fn dam_lake(t: &Terrain, pts: &[P], crest: f32, level: f32) -> (Vec<i32>, f32) {
    let (a, b) = ((pts[0][0], pts[0][1]), (pts[1][0], pts[1][1]));
    dam::fill(&t.grid(), a, b, crest, level, LAKE_CELLS)
}

fn add(t: &mut Terrain, w: Value) -> Result<(), String> {
    let e = t
        .rest
        .entry(KEY)
        .or_insert_with(|| json!({"stufe": STEP, "bauwerke": []}));
    let list = e["bauwerke"].as_array_mut().ok_or("broken wasserbau")?;
    if list.len() >= MAX_WORKS {
        return Err(format!("at most {MAX_WORKS} water structures"));
    }
    list.push(w);
    Ok(())
}

fn base(kind: &str, pts: &[P], crest: f32, level: f32, depth: f32) -> Value {
    let pts: Vec<Value> = pts.iter().map(|p| json!([r2(p[0]), r2(p[1])])).collect();
    json!({"art": kind, "punkte": pts, "krone": r3(crest), "pegel": r3(level), "tiefe": r3(depth)})
}

fn level_at(w: &Water, p: P) -> Option<f32> {
    let l = w.level(p[0], p[1]);
    (!l.is_nan()).then_some(l)
}

/// Shore wall or quay (`mauer`/`kai`) along `pts`, its top `above` m over the water next to
/// it; the higher side is land.
pub fn wall(map: &mut Map, kind: &str, pts: &[P], above: f32) -> Result<Value, String> {
    let canal = map.canal();
    let t = map.terrain_mut(margin())?;
    let water = t.water_view(canal);
    let (mut left, mut right) = (0.0, 0.0);
    let edges: Vec<(P, P)> = pts
        .windows(2)
        .filter(|w| geo::dist(w[0], w[1]) > 0.01)
        .map(|w| {
            let l = geo::dist(w[0], w[1]);
            let d = [(w[1][0] - w[0][0]) / l, (w[1][1] - w[0][1]) / l];
            (geo::lerp(w[0], w[1], 0.5), [-d[1], d[0]])
        })
        .collect();
    for (m, n) in &edges {
        left += t.height_at(m[0] + n[0] * 12.0, m[1] + n[1] * 12.0);
        right += t.height_at(m[0] - n[0] * 12.0, m[1] - n[1] * 12.0);
    }
    let side = if left >= right { 1.0 } else { -1.0 };
    let level = edges
        .iter()
        .flat_map(|(m, n)| {
            [0.0, 4.0, PROBE, PROBE * 2.0].map(|k| [m[0] - n[0] * side * k, m[1] - n[1] * side * k])
        })
        .filter_map(|p| level_at(&water, p))
        .fold(f32::INFINITY, f32::min);
    let found = level.is_finite();
    let level = if found { level } else { SEA };
    let mut w = base(kind, pts, level + above, level, 2.5);
    w["seite"] = json!(side as i64);
    add(t, w)?;
    let mut out = json!({"water_level": r2(level), "crest": r2(level + above)});
    if !found {
        out["warning"] = json!("no water next to the line; sea level assumed");
    }
    Ok(out)
}

/// Harbour basin; edges with water next to them stay open.
pub fn basin(map: &mut Map, pts: &[P], above: f32, depth: f32) -> Result<Value, String> {
    let canal = map.canal();
    let t = map.terrain_mut(margin())?;
    let water = t.water_view(canal);
    let mut open = Vec::new();
    let mut level = f32::INFINITY;
    for i in 0..pts.len() {
        let (a, b) = (pts[i], pts[(i + 1) % pts.len()]);
        let l = geo::dist(a, b).max(1e-3);
        let n = [-(b[1] - a[1]) / l * PROBE, (b[0] - a[0]) / l * PROBE];
        let m = geo::lerp(a, b, 0.5);
        let near = [m, [m[0] + n[0], m[1] + n[1]], [m[0] - n[0], m[1] - n[1]]];
        if let Some(lv) = near.iter().find_map(|p| level_at(&water, *p)) {
            open.push(i);
            level = level.min(lv);
        }
    }
    if open.is_empty() {
        return Err("no edge of the basin touches water; draw it up to the shore".into());
    }
    let mut w = base("becken", pts, level + above, level, depth);
    w["offen"] = json!(open);
    add(t, w)?;
    Ok(json!({"water_level": r2(level), "open_edges": open}))
}

/// Dam holding water `rise` m above the lowest ground of the line.
pub fn dam(map: &mut Map, a: P, b: P, rise: f32, road: bool) -> Result<Value, String> {
    let t = map.terrain_mut(margin())?;
    let low = (0..33)
        .map(|i| geo::lerp(a, b, i as f32 / 32.0))
        .map(|p| t.height_at(p[0], p[1]))
        .fold(f32::INFINITY, f32::min);
    let crest = low + rise + dam::FREEBOARD;
    let (cells, level) = dam_lake(t, &[a, b], crest, low + rise);
    if cells.is_empty() {
        return Err("the dam holds no water: put it across a valley, from slope to slope".into());
    }
    let mut w = base("staumauer", &[a, b], crest, level, 0.0);
    w["strasse"] = json!(road);
    add(t, w)?;
    let area = cells.len() as f32 * t.cell * t.cell;
    Ok(json!({"water_level": r2(level), "crest": r2(crest), "lake_m2": area.round()}))
}

/// Waterfall of `height` m in the river nearest to `p`.
pub fn waterfall(map: &mut Map, p: P, height: f32) -> Result<Value, String> {
    let t = map.terrain.as_mut().ok_or("no river on the map")?;
    let mut best: Option<(usize, usize, f32)> = None;
    for (i, r) in t.rivers.iter().enumerate() {
        for (k, q) in r.iter().enumerate() {
            let d = geo::dist([q.x, q.z], p) - q.width * 0.5;
            if d < FALL_PICK && best.is_none_or(|b| d < b.2) {
                best = Some((i, k, d));
            }
        }
    }
    let (i, k, _) = best.ok_or("no river within 12 m")?;
    let r = &mut t.rivers[i];
    if k + 1 >= r.len() {
        return Err("the river ends here; choose a point further up".into());
    }
    let mut levels: Vec<f32> = r.iter().map(|q| q.level).collect();
    falls::set_fall(&mut levels, k, height);
    crate::water::river::monotone(&mut levels);
    for (q, l) in r.iter_mut().zip(&levels) {
        q.level = *l;
    }
    let drop = levels[k] - levels[k + 1];
    let e = t.rest.entry(KEY);
    let e = e.or_insert_with(|| json!({"stufe": STEP, "bauwerke": []}));
    if height < num(e, "stufe") {
        e["stufe"] = json!(r2(height));
    }
    if drop + 0.01 < height {
        return Ok(json!({"drop": r2(drop),
            "warning": "a river never sinks below the sea level, so the fall is lower"}));
    }
    Ok(json!({"drop": r2(drop)}))
}

/// Removes rivers, lakes and water structures within `r` m of `p`; their number.
pub fn remove(map: &mut Map, p: P, r: f32) -> usize {
    let Some(t) = map.terrain.as_mut() else {
        return 0;
    };
    let count = |t: &Terrain| t.rivers.len() + t.lakes.len() + works(t).len();
    let before = count(t);
    t.rivers.retain(|rv| {
        rv.iter()
            .all(|q| geo::dist([q.x, q.z], p) > r + q.width * 0.5)
    });
    t.lakes.retain(|(q, _)| geo::dist(*q, p) > r);
    let far = |w: &Value| {
        let mut l = line(w);
        if is(w, "becken") {
            if geo::inside(&l, p) {
                return false;
            }
            l.push(l[0]);
        }
        l.windows(2)
            .all(|e| geo::dist(geo::closest(p, e[0], e[1]).0, p) > r)
    };
    if let Some(list) = t
        .rest
        .get_mut(KEY)
        .and_then(|w| w.get_mut("bauwerke"))
        .and_then(Value::as_array_mut)
    {
        list.retain(far);
    }
    if works(t).is_empty() && t.rest.get(KEY).is_some_and(|w| num(w, "stufe") == STEP) {
        t.rest.remove(KEY);
    }
    before - count(t)
}

/// Structures for `map_region`: index, kind, points and heights.
pub fn list(t: &Terrain) -> &[Value] {
    works(t)
}
