//! What is wrong with the place of a house: street, sidewalk, water, other houses, slope and the
//! edge of the map. Same limits as the map check, but answered right when placing.

use crate::catalog;
use crate::check;
use crate::geo::{self, P};
use crate::house_snap::rules::overlaps;
use crate::map::Map;
use crate::map_check::water::Water;
use serde_json::{Value, json};

/// Rise of the ground under a house from which it is reported (m): the house stands on the
/// lowest point, so its uphill side sinks in by this much.
const SLOPE: f32 = 2.5;

pub struct Spots {
    pub bands: Vec<(P, P, f32, f32)>,
    /// The bands without pedestrian zones, for gates and market rows.
    pub open: Vec<(P, P, f32, f32)>,
    pub houses: Vec<(String, [P; 4])>,
    pub water: Water,
    pub bounds: [f32; 4],
}

impl Spots {
    pub fn of(map: &Map) -> Spots {
        let water = match &map.terrain {
            Some(t) => t.water_view(map.canal()),
            None => Water {
                canal: map.canal(),
                ..Default::default()
            },
        };
        Spots {
            bands: check::bands(map),
            open: check::bands_off_lanes(map),
            houses: check::house_polys(map),
            water,
            bounds: map.bounds(),
        }
    }

    /// Everything wrong with house number `i`; it is only compared with houses before number
    /// `upto` (all of them: `usize::MAX`).
    pub fn issues(&self, map: &Map, i: usize, upto: usize) -> Vec<String> {
        let mut out = Vec::new();
        let Some((key, poly)) = self.houses.get(i) else {
            return out;
        };
        let near = |half: &dyn Fn(f32, f32) -> f32| {
            let hit = |(a, b, band, road): &(P, P, f32, f32)| {
                geo::poly_near_seg(poly, *a, *b, half(*band, *road) - 0.2)
            };
            let over = catalog::get().spans_lane(key);
            (if over { &self.open } else { &self.bands })
                .iter()
                .any(hit)
        };
        if near(&|_, road| road) {
            out.push("stands on the roadway".into());
        } else if near(&|band, _| band) {
            out.push("reaches into the sidewalk".into());
        }
        let spots = samples(poly);
        if spots.iter().any(|p| self.water.is_water(p[0], p[1])) {
            out.push("stands in water".into());
        }
        let others = self.houses.iter().enumerate().take(upto);
        let over: Vec<String> = others
            .filter(|(k, (_, q))| *k != i && overlaps(poly, q))
            .map(|(k, _)| k.to_string())
            .take(5)
            .collect();
        if !over.is_empty() {
            out.push(format!("overlaps house {}", over.join(", ")));
        }
        let b = self.bounds;
        if poly
            .iter()
            .any(|p| p[0] < b[0] || p[0] > b[2] || p[1] < b[1] || p[1] > b[3])
        {
            out.push("reaches over the edge of the map".into());
        }
        let ys = spots.iter().map(|p| map.ground(p[0], p[1]));
        let (lo, hi) = ys.fold((f32::MAX, f32::MIN), |a, y| (a.0.min(y), a.1.max(y)));
        if hi - lo > SLOPE {
            out.push(format!("ground rises {:.1} m under it", hi - lo));
        }
        out
    }

    /// The houses `ids` with something wrong, for the answer of a tool.
    pub fn report(&self, map: &Map, ids: impl Iterator<Item = usize>) -> Vec<Value> {
        ids.filter_map(|i| {
            let issues = self.issues(map, i, usize::MAX);
            let c = geo::lerp(self.houses.get(i)?.1[0], self.houses[i].1[2], 0.5);
            (!issues.is_empty()).then(
                || json!({"index": i, "x": c[0].round(), "z": c[1].round(), "issues": issues}),
            )
        })
        .collect()
    }
}

/// A grid of points over the footprint, at most 4 m apart.
pub fn samples(q: &[P; 4]) -> Vec<P> {
    let steps = |a: P, b: P| (geo::dist(a, b) / 4.0).ceil().max(1.0) as usize;
    let (n, m) = (steps(q[0], q[1]), steps(q[0], q[3]));
    let mut out = Vec::with_capacity((n + 1) * (m + 1));
    for i in 0..=n {
        let t = i as f32 / n as f32;
        let (a, b) = (geo::lerp(q[0], q[1], t), geo::lerp(q[3], q[2], t));
        out.extend((0..=m).map(|k| geo::lerp(a, b, k as f32 / m as f32)));
    }
    out
}

/// Places `new` houses. With `skip` the ones with something wrong are left out. The answer
/// lists every problem; `index` counts all houses of the map as `map_region` does.
pub fn place(map: &mut Map, new: Vec<Value>, skip: bool) -> Value {
    let from = map.sub("gebaeude", "gesetzt").len();
    let keys: Vec<Value> = new.iter().map(|h| h["key"].clone()).collect();
    let n = new.len();
    map.sub_mut("gebaeude", "gesetzt").extend(new);
    let spots = Spots::of(map);
    if !skip {
        let bad = spots.report(map, from..from + n);
        let mut out = json!({"placed": n, "first_index": from});
        if !bad.is_empty() {
            out["problems"] = json!(bad);
        }
        return out;
    }
    let mut left_out = Vec::new();
    let mut keep = vec![true; n];
    for k in 0..n {
        // Earlier ones that were left out themselves are in nobody's way.
        let mut issues = spots.issues(map, from + k, 0);
        let (_, poly) = &spots.houses[from + k];
        let hit = (0..from + k)
            .find(|i| (*i < from || keep[*i - from]) && overlaps(poly, &spots.houses[*i].1));
        issues.extend(hit.map(|_| "overlaps another house".to_string()));
        if !issues.is_empty() {
            keep[k] = false;
            left_out.push(json!({"number": k, "key": keys[k], "issues": issues}));
        }
    }
    let mut i = 0;
    map.sub_mut("gebaeude", "gesetzt").retain(|_| {
        i += 1;
        i <= from || keep[i - 1 - from]
    });
    json!({"placed": n - left_out.len(), "first_index": from, "left_out": left_out})
}

/// true for a building model the game has.
pub fn known(key: &str) -> bool {
    catalog::valid_key(key) && catalog::get().building_rect(key).is_some()
}
