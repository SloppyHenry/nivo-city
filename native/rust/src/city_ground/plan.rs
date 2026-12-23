//! What the ground between the streets is made of: paved between high-rises, a strip of
//! paving around houses elsewhere, grass only where there is real green.

use crate::plan_geo::{P, area, inside};

/// Open country: nothing is built on it, the landscape of the map stays.
pub const WILD: u8 = 0;
pub const LAWN: u8 = 1;
pub const SLABS: u8 = 2;
pub const GRAVEL: u8 = 3;
pub const YARD: u8 = 4;

/// Districts of high-rises and closed rows: paved from street to street.
const CORE: [&str; 4] = ["TÜRMEVIERTEL", "KULTURMEILE", "ALTSTADT", "BAHNHOFSVIERTEL"];
const PARKS: [&str; 1] = ["STADTPARK"];
const HOUSING: [&str; 2] = ["WOHNBLOCKS", "SUEDSTADT"];
const SLUMS: [&str; 3] = ["SLUMS", "BLECHVIERTEL", "BRUECKENVIERTEL"];
const INDUSTRY: [&str; 3] = ["INDUSTRIE", "INDUSTRIE_OST", "VELAHAFEN"];

/// Share of a block under houses from which it counts as built up.
const BUILT: f32 = 0.02;
/// Share from which a block without a district is paved like the core.
const DENSE: f32 = 0.2;
/// Empty blocks above this area (m²) are open country, not a lawn.
const LAWN_MAX: f32 = 40_000.0;

/// Paving around the houses of a core block above `LAWN_MAX` (m); its empty middle stays green.
const CORE_REACH: f32 = 20.0;

/// Ground of one block.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Ground {
    /// Whole block.
    pub base: u8,
    /// Around its houses, `reach` m wide; `WILD` = nothing extra.
    pub around: u8,
    pub reach: f32,
}

const fn ground(base: u8, around: u8, reach: f32) -> Ground {
    Ground {
        base,
        around,
        reach,
    }
}

pub fn ground_of(district: &str, share: f32, area: f32) -> Ground {
    let green = if area > LAWN_MAX && share < BUILT {
        WILD
    } else {
        LAWN
    };
    if PARKS.contains(&district) {
        return ground(LAWN, WILD, 0.0);
    }
    if CORE.contains(&district) && area > LAWN_MAX {
        return ground(LAWN, SLABS, CORE_REACH);
    }
    if CORE.contains(&district) || share >= DENSE && district.is_empty() {
        return ground(SLABS, WILD, 0.0);
    }
    if HOUSING.contains(&district) {
        return ground(green, SLABS, 3.0);
    }
    if SLUMS.contains(&district) {
        return ground(green, GRAVEL, 6.0);
    }
    if INDUSTRY.contains(&district) {
        return ground(green, YARD, 9.0);
    }
    ground(green, SLABS, 5.0)
}

fn middle(poly: &[P]) -> P {
    let n = poly.len().max(1) as f32;
    let s = poly
        .iter()
        .fold([0.0, 0.0], |s, p| [s[0] + p[0], s[1] + p[1]]);
    [s[0] / n, s[1] / n]
}

/// Smallest polygon of `rings` that holds `p`.
pub fn holder(p: P, rings: &[Ring]) -> Option<usize> {
    let mut best: Option<usize> = None;
    for (i, r) in rings.iter().enumerate() {
        if p[0] < r.lo[0] || p[1] < r.lo[1] || p[0] > r.hi[0] || p[1] > r.hi[1] {
            continue;
        }
        if best.is_none_or(|b| r.area < rings[b].area) && inside(&r.poly, p) {
            best = Some(i);
        }
    }
    best
}

/// Polygon with its bounds and area.
#[derive(Clone, Debug, Default)]
pub struct Ring {
    pub poly: Vec<P>,
    pub lo: P,
    pub hi: P,
    pub area: f32,
}

impl Ring {
    pub fn new(poly: Vec<P>) -> Self {
        let mut lo = [f32::INFINITY; 2];
        let mut hi = [f32::NEG_INFINITY; 2];
        for p in &poly {
            for k in 0..2 {
                lo[k] = lo[k].min(p[k]);
                hi[k] = hi[k].max(p[k]);
            }
        }
        let area = area(&poly).abs();
        Self { poly, lo, hi, area }
    }
}

/// Ground of every block and the block of every house (`None` = in open country).
pub fn plan(
    rings: &[Ring],
    districts: &[String],
    houses: &[Vec<P>],
) -> (Vec<Ground>, Vec<Option<usize>>) {
    let homes: Vec<Option<usize>> = houses.iter().map(|h| holder(middle(h), rings)).collect();
    let mut built = vec![0.0f32; rings.len()];
    for (h, at) in houses.iter().zip(&homes) {
        if let Some(i) = at {
            built[*i] += area(h).abs();
        }
    }
    let grounds = rings
        .iter()
        .enumerate()
        .map(|(i, r)| {
            let name = districts.get(i).map_or("", String::as_str);
            ground_of(name, built[i] / r.area.max(1.0), r.area)
        })
        .collect();
    (grounds, homes)
}

/// Triangles (three points each) cut along a grid of `step` m, so they can follow the terrain.
pub fn split(tris: &[P], step: f32) -> Vec<P> {
    let mut out = Vec::new();
    for t in tris.as_chunks::<3>().0 {
        let lo = [0, 1].map(|k| (t.iter().map(|p| p[k]).fold(f32::MAX, f32::min) / step).floor());
        let hi = [0, 1].map(|k| (t.iter().map(|p| p[k]).fold(f32::MIN, f32::max) / step).ceil());
        for x in lo[0] as i32..hi[0] as i32 {
            for z in lo[1] as i32..hi[1] as i32 {
                let mut part = t.to_vec();
                for (axis, sign, at) in [
                    (0, 1.0, x as f32 * step),
                    (0, -1.0, (x + 1) as f32 * step),
                    (1, 1.0, z as f32 * step),
                    (1, -1.0, (z + 1) as f32 * step),
                ] {
                    part = cut(&part, axis, sign, at);
                }
                for k in 2..part.len() {
                    out.extend([part[0], part[k - 1], part[k]]);
                }
            }
        }
    }
    out
}

/// Convex polygon without the side where `sign * (p[axis] - at)` is negative.
fn cut(poly: &[P], axis: usize, sign: f32, at: f32) -> Vec<P> {
    let side = |p: &P| sign * (p[axis] - at);
    let mut out = Vec::with_capacity(poly.len() + 1);
    for (i, a) in poly.iter().enumerate() {
        let b = &poly[(i + 1) % poly.len()];
        let (da, db) = (side(a), side(b));
        if da >= 0.0 {
            out.push(*a);
        }
        if (da > 0.0 && db < 0.0) || (da < 0.0 && db > 0.0) {
            let t = da / (da - db);
            let mut p = [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
            p[axis] = at;
            out.push(p);
        }
    }
    out
}
