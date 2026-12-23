//! Placing many things at once: houses in a row along streets (front to the street, front
//! edge on the sidewalk edge, the editor's rule in `house_snap`), plants scattered in an area
//! with a minimum distance. Everything placed avoids streets, houses and water.

use crate::catalog;
use crate::check;
use crate::geo::{self, P};
use crate::house_snap::rules::{self, Band};
use crate::map::Map;
use crate::streets::{id, node_index, polyline, r2};
use serde_json::{Value, json};

/// Small deterministic random numbers (xorshift), so a seed gives the same result.
pub struct Rng(u64);

impl Rng {
    pub fn new(seed: i64) -> Rng {
        Rng((seed as u64).wrapping_mul(0x9E37_79B9_7F4A_7C15) | 1)
    }
    pub fn next(&mut self) -> f32 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        (self.0 >> 40) as f32 / (1u64 << 24) as f32
    }
    pub fn pick<'a>(&mut self, v: &'a [String]) -> &'a str {
        &v[((self.next() * v.len() as f32) as usize).min(v.len() - 1)]
    }
}

pub struct Blockers {
    bands: Vec<(P, P, f32, f32)>,
    /// The same bands for the placement rules shared with the editor.
    fronts: Vec<Band>,
    houses: Vec<[P; 4]>,
    water: crate::map_check::water::Water,
    bounds: [f32; 4],
}

impl Blockers {
    pub fn of(map: &Map) -> Blockers {
        let water = match &map.terrain {
            Some(t) => t.water_view(map.canal()),
            None => crate::map_check::water::Water {
                canal: map.canal(),
                ..Default::default()
            },
        };
        let bands = check::bands(map);
        let fronts = bands.iter().map(|&(a, b, half, _)| Band { a, b, half });
        Blockers {
            fronts: fronts.collect(),
            bands,
            houses: check::house_polys(map)
                .into_iter()
                .map(|(_, p)| p)
                .collect(),
            water,
            bounds: map.bounds(),
        }
    }

    pub fn house_free(&self, poly: &[P; 4]) -> bool {
        self.house_ok(poly, None)
    }

    /// Like [`Self::house_free`], without comparing with house number `skip`.
    pub fn house_ok(&self, poly: &[P; 4], skip: Option<usize>) -> bool {
        let b = self.bounds;
        poly.iter()
            .all(|p| p[0] >= b[0] && p[0] <= b[2] && p[1] >= b[1] && p[1] <= b[3])
            && !poly
                .iter()
                .chain([&geo::lerp(poly[0], poly[2], 0.5)])
                .any(|p| self.water.is_water(p[0], p[1]))
            && !rules::collides(poly, &self.fronts)
            && !self
                .houses
                .iter()
                .enumerate()
                .any(|(i, q)| skip != Some(i) && touches(poly, q))
    }

    pub fn spot_free(&self, p: P, clear: f32) -> bool {
        !self.water.is_water(p[0], p[1])
            && !self
                .bands
                .iter()
                .any(|(a, c, h, _)| geo::dist(geo::closest(p, *a, *c).0, p) < h + clear)
            && !self.houses.iter().any(|q| geo::inside(q, p))
    }
}

fn touches(a: &[P; 4], b: &[P; 4]) -> bool {
    let n = 4;
    a.iter().any(|p| geo::inside(b, *p))
        || b.iter().any(|p| geo::inside(a, *p))
        || (0..n).any(|i| {
            (0..n).any(|j| geo::seg_dist(a[i], a[(i + 1) % n], b[j], b[(j + 1) % n]) < 0.5)
        })
}

pub struct Row<'a> {
    pub segments: Option<Vec<i64>>,
    pub keys: Vec<String>,
    pub sides: Vec<f32>,
    pub gap: f32,
    pub end_clear: f32,
    pub seed: i64,
    pub max: usize,
    /// Only where this holds for the middle of the house.
    pub within: Option<&'a dyn Fn(P) -> bool>,
    /// Share of the free spots that get a house.
    pub density: f32,
}

/// Houses along the street pieces; returns the number placed.
pub fn houses_along(map: &mut Map, row: &Row) -> Result<usize, String> {
    let cat = catalog::get();
    let nodes = node_index(map);
    let mut rng = Rng::new(row.seed);
    let mut blk = Blockers::of(map);
    let mut edges: Vec<(P, P, f32, f32)> = Vec::new();
    for seg in map.list("segmente") {
        // Raised and lowered streets have no fronts at ground level.
        if seg.get("kind").and_then(Value::as_str) != Some("strasse")
            || seg.get("bauart").is_some()
            || seg.get("profil_hand").and_then(Value::as_bool) == Some(true)
        {
            continue;
        }
        if row
            .segments
            .as_ref()
            .is_some_and(|l| !id(seg).is_some_and(|i| l.contains(&i)))
        {
            continue;
        }
        let half = cat.band_half(seg);
        for w in polyline(seg, &nodes).windows(2) {
            edges.extend(row.sides.iter().map(|side| (w[0], w[1], half, *side)));
        }
    }
    let mut placed = Vec::new();
    for (i, (a, b, half, side)) in edges.iter().enumerate() {
        // An even share of what is left, so a small `max` spreads over all streets.
        let share = (row.max - placed.len()).div_ceil(edges.len() - i);
        let most = placed.len() + share;
        row_on_edge(
            *a,
            *b,
            *half,
            *side,
            row,
            most,
            &mut rng,
            &mut blk,
            &mut placed,
        );
    }
    let n = placed.len();
    map.sub_mut("gebaeude", "gesetzt").extend(placed);
    Ok(n)
}

#[allow(clippy::too_many_arguments)]
fn row_on_edge(
    a: P,
    b: P,
    half: f32,
    side: f32,
    row: &Row,
    most: usize,
    rng: &mut Rng,
    blk: &mut Blockers,
    out: &mut Vec<Value>,
) {
    let cat = catalog::get();
    let len = geo::dist(a, b);
    let band = Band { a, b, half };
    // A point on the side to build on: right of a-b for side 1.
    let mid = geo::lerp(a, b, 0.5);
    let beside = [mid[0] - (b[1] - a[1]) * side, mid[1] + (b[0] - a[0]) * side];
    let mut t = row.end_clear;
    let mut tries = 0;
    while t < len - row.end_clear && out.len() < most && tries < 400 {
        tries += 1;
        let key = rng.pick(&row.keys).to_string();
        let Some(r) = cat.building_rect(&key) else {
            t += 4.0;
            continue;
        };
        if t + r[2] > len - row.end_clear {
            t += 2.0;
            continue;
        }
        // The model's origin need not be the middle of its footprint.
        let off = (r[0] + r[2] * 0.5) * side;
        let at = rules::front_at(&band, t + r[2] * 0.5 - off, beside, r);
        let (pos, rot) = (at.pos, at.rot);
        let poly = geo::footprint(pos, rot, r);
        let mid = geo::lerp(poly[0], poly[2], 0.5);
        if row.within.is_some_and(|w| !w(mid)) {
            t += 4.0;
        } else if blk.house_free(&poly) {
            if row.density < 1.0 && rng.next() >= row.density {
                t += r[2] + row.gap;
                continue;
            }
            out.push(json!({"key": key, "x": r2(pos[0]), "z": r2(pos[1]), "rot": r2(rot.rem_euclid(360.0))}));
            blk.houses.push(poly);
            t += r[2] + row.gap;
        } else {
            t += 2.0;
        }
    }
}

pub struct Scatter {
    pub poly: Vec<P>,
    pub keys: Vec<String>,
    pub density: f32,
    pub min_dist: f32,
    pub seed: i64,
}

/// Plants in the polygon: `density` per 100 m², at least `min_dist` apart.
pub fn scatter(map: &mut Map, sc: &Scatter) -> usize {
    let mut rng = Rng::new(sc.seed);
    let blk = Blockers::of(map);
    let want = ((geo::area(&sc.poly) / 100.0 * sc.density) as usize).min(20_000);
    let (mut x0, mut z0, mut x1, mut z1) = (f32::MAX, f32::MAX, f32::MIN, f32::MIN);
    for p in &sc.poly {
        (x0, z0, x1, z1) = (x0.min(p[0]), z0.min(p[1]), x1.max(p[0]), z1.max(p[1]));
    }
    let cell = sc.min_dist.max(0.5);
    let mut taken: std::collections::HashMap<(i64, i64), P> = Default::default();
    let mut out = Vec::new();
    let mut tries = 0;
    while out.len() < want && tries < want * 30 + 100 {
        tries += 1;
        let p = [x0 + rng.next() * (x1 - x0), z0 + rng.next() * (z1 - z0)];
        if !geo::inside(&sc.poly, p) || !blk.spot_free(p, 0.5) {
            continue;
        }
        let k = ((p[0] / cell).floor() as i64, (p[1] / cell).floor() as i64);
        let near = (-1..=1).any(|dx| {
            (-1..=1).any(|dz| {
                taken
                    .get(&(k.0 + dx, k.1 + dz))
                    .is_some_and(|q| geo::dist(*q, p) < sc.min_dist)
            })
        });
        if near {
            continue;
        }
        taken.insert(k, p);
        let key = rng.pick(&sc.keys).to_string();
        out.push(json!({"key": key, "x": r2(p[0]), "z": r2(p[1]),
            "rot": (rng.next() as f64 * 3600.0).round() / 10.0,
            "scale": ((0.85 + rng.next() * 0.3) as f64 * 1000.0).round() / 1000.0}));
    }
    let n = out.len();
    map.sub_mut("gruen", "objekte").extend(out);
    n
}
