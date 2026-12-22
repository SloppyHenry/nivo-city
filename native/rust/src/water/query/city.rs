//! The flat city water of the world map (`WorldGround`, `CityWater`): rivers as polylines
//! of fixed width and lakes as polygons, all at one level, with a gentle bed below.

use crate::water::grid::smoothstep;

/// Edge of a bucket of the segment index in m.
const BUCKET: f32 = 32.0;
/// Speed of the flow in m/s per m of drop per m, and its limits.
const FLOW_PER_SLOPE: f32 = 10.0;
const FLOW_MIN: f32 = 0.2;
const FLOW_MAX: f32 = 1.2;
const FLOW_BASE: f32 = 0.3;

/// One city river: points (x, z, natural height of the map), half width, depth below the level.
pub struct CityRiver {
    pub pts: Vec<(f32, f32, f32)>,
    pub half: f32,
    pub depth: f32,
}

/// One city lake: outline (x, z) and depth below the level.
pub struct CityLake {
    pub pts: Vec<(f32, f32)>,
    pub depth: f32,
    lo: (f32, f32),
    hi: (f32, f32),
}

impl CityLake {
    pub fn new(pts: Vec<(f32, f32)>, depth: f32) -> Self {
        let mut lo = (f32::INFINITY, f32::INFINITY);
        let mut hi = (f32::NEG_INFINITY, f32::NEG_INFINITY);
        for p in &pts {
            lo = (lo.0.min(p.0), lo.1.min(p.1));
            hi = (hi.0.max(p.0), hi.1.max(p.1));
        }
        Self { pts, depth, lo, hi }
    }
}

/// Depth of a city river of width `width` (the 75 m river gets 3.5 m, a 16 m creek 1.5 m).
pub fn depth_for(width: f32) -> f32 {
    (width * 0.047).clamp(1.2, 3.5)
}

/// Width of the sloping shore of a body with half width `half`.
pub fn shore(half: f32) -> f32 {
    (half * 0.5).clamp(3.0, 14.0)
}

/// Bed height `e` m inside the edge: from `edge` at the edge smoothly down to `level - depth`.
pub fn profile(e: f32, half: f32, depth: f32, level: f32, edge: f32) -> f32 {
    let t = smoothstep((e / shore(half)).clamp(0.0, 1.0));
    edge + (level - depth - edge) * t
}

/// Result of a city lookup: level, bed, flow.
pub struct Hit {
    pub level: f32,
    pub bed: f32,
    pub flow: (f32, f32),
}

/// All city water with a bucket index of the river segments.
#[derive(Default)]
pub struct City {
    pub rivers: Vec<CityRiver>,
    pub lakes: Vec<CityLake>,
    pub level: f32,
    /// Bed height right at the edge (just below the land layer).
    pub edge: f32,
    index: std::collections::HashMap<(i32, i32), Vec<(u32, u32)>>,
}

fn key(x: f32, z: f32) -> (i32, i32) {
    ((x / BUCKET).floor() as i32, (z / BUCKET).floor() as i32)
}

impl City {
    pub fn new(rivers: Vec<CityRiver>, lakes: Vec<CityLake>, level: f32, edge: f32) -> Self {
        let mut c = City {
            rivers,
            lakes,
            level,
            edge,
            index: Default::default(),
        };
        c.build_index();
        c
    }

    fn build_index(&mut self) {
        for (ri, r) in self.rivers.iter().enumerate() {
            for (si, w) in r.pts.windows(2).enumerate() {
                let m = r.half;
                let a = key(w[0].0.min(w[1].0) - m, w[0].1.min(w[1].1) - m);
                let b = key(w[0].0.max(w[1].0) + m, w[0].1.max(w[1].1) + m);
                for i in a.0..=b.0 {
                    for k in a.1..=b.1 {
                        self.index
                            .entry((i, k))
                            .or_default()
                            .push((ri as u32, si as u32));
                    }
                }
            }
        }
    }

    pub fn is_empty(&self) -> bool {
        self.rivers.is_empty() && self.lakes.is_empty()
    }

    /// Water at (x, z), None on land.
    pub fn at(&self, x: f32, z: f32) -> Option<Hit> {
        self.river_at(x, z).or_else(|| self.lake_at(x, z))
    }

    fn river_at(&self, x: f32, z: f32) -> Option<Hit> {
        let segs = self.index.get(&key(x, z))?;
        let mut best: Option<(f32, u32, u32, f32)> = None;
        for &(ri, si) in segs {
            let r = &self.rivers[ri as usize];
            let (a, b) = (r.pts[si as usize], r.pts[si as usize + 1]);
            let (d, t) = seg_dist(a, b, x, z);
            if d <= r.half && best.is_none_or(|q| d / r.half < q.0) {
                best = Some((d / r.half, ri, si, t));
            }
        }
        let (rel, ri, si, _) = best?;
        let r = &self.rivers[ri as usize];
        let (a, b) = (r.pts[si as usize], r.pts[si as usize + 1]);
        let e = (1.0 - rel) * r.half;
        let len = ((b.0 - a.0).powi(2) + (b.1 - a.1).powi(2)).sqrt().max(1e-3);
        let slope = ((a.2 - b.2) / len).max(0.0);
        let speed =
            (FLOW_BASE + slope * FLOW_PER_SLOPE).clamp(FLOW_MIN, FLOW_MAX) * (1.0 - rel * rel);
        Some(Hit {
            level: self.level,
            bed: profile(e, r.half, r.depth, self.level, self.edge),
            flow: ((b.0 - a.0) / len * speed, (b.1 - a.1) / len * speed),
        })
    }

    fn lake_at(&self, x: f32, z: f32) -> Option<Hit> {
        for l in &self.lakes {
            if x < l.lo.0 || x > l.hi.0 || z < l.lo.1 || z > l.hi.1 {
                continue;
            }
            if !crate::water::works::shape::inside(&l.pts, x, z) {
                continue;
            }
            let n = l.pts.len();
            let e = (0..n)
                .map(|i| seg_dist3(l.pts[i], l.pts[(i + 1) % n], x, z))
                .fold(f32::INFINITY, f32::min);
            let half = 0.5 * (l.hi.0 - l.lo.0).min(l.hi.1 - l.lo.1);
            return Some(Hit {
                level: self.level,
                bed: profile(e, half, l.depth, self.level, self.edge),
                flow: (0.0, 0.0),
            });
        }
        None
    }
}

/// Distance of (x, z) to segment a–b and the parameter along it.
pub fn seg_dist(a: (f32, f32, f32), b: (f32, f32, f32), x: f32, z: f32) -> (f32, f32) {
    let (dx, dz) = (b.0 - a.0, b.1 - a.1);
    let l2 = (dx * dx + dz * dz).max(1e-9);
    let t = (((x - a.0) * dx + (z - a.1) * dz) / l2).clamp(0.0, 1.0);
    (
        ((x - a.0 - dx * t).powi(2) + (z - a.1 - dz * t).powi(2)).sqrt(),
        t,
    )
}

fn seg_dist3(a: (f32, f32), b: (f32, f32), x: f32, z: f32) -> f32 {
    seg_dist((a.0, a.1, 0.0), (b.0, b.1, 0.0), x, z).0
}
