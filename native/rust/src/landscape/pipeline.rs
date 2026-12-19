//! Generator pipeline: shape (relief + town core), erosion passes, then water (lakes,
//! rivers, canal) and ground types. Pure functions over the height grid, deterministic per
//! seed; `mod.rs` only converts the Godot types.

use super::course::{self, Ctx};
use super::flow::{self, Flow};
use super::lakes::{self, Lake};
use super::params::{Params, Template};
use super::rivers::{self, End};
use super::town::{self, Core, HOUSE, ROAD};
use super::{canal, erode, relief, soil};
use crate::terrain_tools::grid::Field;
use crate::water::river::RiverPoint;

/// Rivers keep this distance (m) to houses when routing.
const HOUSE_GAP: f32 = 24.0;
/// Extra height (m) of cells the water should go around: near houses, on streets, in the core.
const HOUSE_COST: f32 = 60.0;
/// Room (m) a lake keeps to streets and houses.
const LAKE_GAP: f32 = 16.0;
const ROAD_COST: f32 = 3.0;
const CORE_COST: f32 = 6.0;

pub struct Output {
    pub water: Vec<u8>,
    pub soil: Vec<u8>,
    pub rivers: Vec<(Vec<RiverPoint>, End)>,
    pub lakes: Vec<Lake>,
}

/// Relief with the town core on the present `ground` (empty: flat on the core level).
pub fn shape(f: &Field, p: &Params, keep: &[u8], ground: &[f32]) -> Vec<f32> {
    let mut h = relief::relief(f, p);
    let core = town::build(f, p, keep, &h);
    town::apply(&mut h, &core, p.terraces, ground);
    h
}

/// Erosion pass `k`; `base` = heights after [`shape`].
pub fn erode(h: &mut [f32], base: &[f32], f: &Field, p: &Params, keep: &[u8], k: usize) {
    let core = town::build(f, p, keep, base);
    let locked: Vec<u8> = (0..f.len())
        .map(|i| u8::from(core.locked(keep, i)))
        .collect();
    erode::pass(h, base, f, &locked, p, k);
}

/// Cells no lake may cover: streets and houses plus [`LAKE_GAP`].
fn lake_blocked(f: &Field, keep: &[u8]) -> Vec<bool> {
    let kept: Vec<bool> = (0..f.len())
        .map(|i| keep.get(i).is_some_and(|k| *k != 0))
        .collect();
    town::distance(f, &kept)
        .iter()
        .map(|d| *d <= LAKE_GAP)
        .collect()
}

/// Distance of every cell to the nearest house in m.
pub fn house_distance(f: &Field, keep: &[u8]) -> Vec<f32> {
    let houses: Vec<bool> = (0..f.len())
        .map(|i| keep.get(i).is_some_and(|k| k & HOUSE != 0))
        .collect();
    town::distance(f, &houses)
}

/// Lakes, rivers, canal and ground types on the eroded heights `h`.
pub fn water(h: &[f32], f: &Field, p: &Params, keep: &[u8]) -> Output {
    let core = town::build(f, p, keep, h);
    let house = house_distance(f, keep);
    let flow = route(f, h, keep, &core, &house);
    let blocked = lake_blocked(f, keep);
    let (lakes, basin) = if p.rivers > 0.0 {
        lakes::find(f, h, &blocked)
    } else {
        (Vec::new(), vec![-1; f.len()])
    };
    // Lake index on the water, -2 on the dry rest of a basin (no river starts there).
    let mut lake_of: Vec<i32> = basin
        .iter()
        .map(|b| if *b >= 0 { -2 } else { -1 })
        .collect();
    for (li, l) in lakes.iter().enumerate() {
        for &c in &l.cells {
            lake_of[c as usize] = li as i32;
        }
    }
    let mut out_rivers = Vec::new();
    if p.rivers > 0.0 {
        let total: f32 = flow.acc_total;
        let courses = rivers::trace(
            f,
            h,
            &flow.flow,
            &lake_of,
            rivers::threshold(total, p.rivers),
        );
        let ctx = Ctx {
            f,
            h,
            acc: &flow.flow.acc,
            house: &house,
            core: &core.weight,
            rivers: p.rivers,
            seed: p.seed,
        };
        for c in &courses {
            let last = *c.cells.last().unwrap_or(&0);
            let lv = (c.end == End::Lake).then(|| lakes[lake_of[last] as usize].level);
            let mut pts = course::shape(&ctx, c, lv);
            if c.end == End::River {
                join(&mut pts, &out_rivers);
            }
            if pts.len() >= 3 {
                out_rivers.push((pts, c.end));
            }
        }
    }
    if p.template == Template::Canal {
        let pts = canal::build(f, h, &house, p);
        if pts.len() >= 3 {
            out_rivers.insert(0, (pts, End::Edge));
        }
    }
    let (water, soil) = soil::classify(f, h, &core.weight, p.seed);
    Output {
        water,
        soil,
        rivers: out_rivers,
        lakes,
    }
}

/// Moves the mouth of a tributary onto the nearest point of a river made before (that
/// one may have swung away from the shared cell); the level stays monotone.
fn join(pts: &mut [RiverPoint], rivers: &[(Vec<RiverPoint>, End)]) {
    let Some(last) = pts.last().copied() else {
        return;
    };
    let near = rivers
        .iter()
        .flat_map(|(r, _)| r.iter())
        .min_by(|a, b| {
            let da = (a.x - last.x).hypot(a.z - last.z);
            let db = (b.x - last.x).hypot(b.z - last.z);
            da.total_cmp(&db)
        })
        .copied();
    if let (Some(q), Some(end)) = (near, pts.last_mut()) {
        end.x = q.x;
        end.z = q.z;
        end.level = end.level.min(q.level.max(crate::water::river::SEA));
    }
}

struct Routed {
    flow: Flow,
    acc_total: f32,
}

/// Drainage over the heights with costs around houses, streets and the core.
fn route(f: &Field, h: &[f32], keep: &[u8], core: &Core, house: &[f32]) -> Routed {
    let n = f.len();
    let mut hr = h.to_vec();
    let mut rain = vec![0.0f32; n];
    for i in 0..n {
        let k = keep.get(i).copied().unwrap_or(0);
        if house[i] < HOUSE_GAP {
            hr[i] += HOUSE_COST;
        } else if k & ROAD != 0 {
            hr[i] += ROAD_COST;
        } else if core.weight[i] > 0.5 {
            hr[i] += CORE_COST;
        }
        if core.weight[i] < 0.3 {
            rain[i] = 1.0 + h[i].max(0.0) / 150.0;
        }
    }
    let flow = flow::route(f, &hr, &rain);
    Routed {
        flow,
        acc_total: rain.iter().sum(),
    }
}
