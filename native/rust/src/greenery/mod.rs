//! Growth brush of the editor (counterpart of `GrowthBrush` in `src/build/houses/`): scatter of
//! forest, meadow, bushes, rock and reed by rules, see [`scatter`].

pub(crate) mod scatter;

use crate::water::bed;
use crate::water::grid::Grid;
use crate::water::river::RiverPoint;
use crate::water::unpack;
use godot::prelude::*;
use scatter::{Area, Ground, KINDS};
use std::collections::HashMap;

/// Bucket size of the blocked shapes in m.
const BUCKET: f32 = 32.0;

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct GreeneryScatterNative;

#[godot_api]
impl GreeneryScatterNative {
    /// Plants in `area` (x, y = center, z = radius > 0: circle; otherwise `rect`) at `density`
    /// per 100 m² with weights `mix` (forest, meadow, bush, rock, reed): 3 floats each
    /// (x, z, kind). `water` = 1 per water cell of the grid, `rivers` packed like
    /// `WaterSet`; `polys` (house footprints, zones) and `lines` (x, z, half width per point)
    /// block the ground.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn scatter(
        heights: PackedFloat32Array,
        size: Vector2i,
        origin: Vector2,
        cell: f32,
        water: PackedByteArray,
        rivers: Array<PackedFloat32Array>,
        polys: Array<PackedVector2Array>,
        lines: Array<PackedVector3Array>,
        circle: Vector3,
        rect: Rect2,
        density: f32,
        mix: PackedFloat32Array,
        seed: i64,
    ) -> PackedFloat32Array {
        let grid = Grid {
            heights: heights.as_slice(),
            cols: size.x,
            rows: size.y,
            ox: origin.x,
            oz: origin.y,
            cell,
        };
        if !grid.valid() || water.len() != heights.len() {
            return PackedFloat32Array::new();
        }
        let dist = water_distance(&grid, water.as_slice());
        let rs: Vec<Vec<RiverPoint>> = rivers.iter_shared().map(|r| unpack(r.as_slice())).collect();
        let water_at = |x: f32, z: f32| {
            let (ix, iz) = grid.cell_of(x, z);
            let mut d = if ix >= 0 && iz >= 0 && ix < grid.cols && iz < grid.rows {
                dist[(iz * grid.cols + ix) as usize]
            } else {
                f32::INFINITY
            };
            for r in &rs {
                if let Some(n) = bed::nearest(r, x, z) {
                    d = d.min((n.d - n.half).max(0.0));
                }
            }
            d
        };
        let block = Blocker::new(&polys, &lines);
        let blocked = |x: f32, z: f32| block.hit(x, z);
        let g = Ground {
            grid,
            water: &water_at,
            blocked: &blocked,
        };
        let area = if circle.z > 0.0 {
            Area::Circle((circle.x, circle.y), circle.z)
        } else {
            Area::Rect(
                (rect.position.x, rect.position.y),
                (rect.end().x, rect.end().y),
            )
        };
        let mut m = [0.0f32; KINDS];
        for (k, v) in mix.as_slice().iter().take(KINDS).enumerate() {
            m[k] = *v;
        }
        let v: Vec<f32> = scatter::scatter(&g, area, density, &m, seed as u32)
            .into_iter()
            .flat_map(|(x, z, k)| [x, z, k as f32])
            .collect();
        PackedFloat32Array::from(v.as_slice())
    }
}

/// Distance in m from every cell center to the nearest water cell (chamfer 3-4 on the grid);
/// 0 in water, a large value without any water.
pub fn water_distance(g: &Grid, water: &[u8]) -> Vec<f32> {
    let (c, r) = (g.cols as usize, g.rows as usize);
    let big = 1.0e6;
    let mut d: Vec<f32> = water
        .iter()
        .map(|&w| if w != 0 { 0.0 } else { big })
        .collect();
    let (a, b) = (g.cell, g.cell * std::f32::consts::SQRT_2);
    let at = |x: usize, z: usize| z * c + x;
    for z in 0..r {
        for x in 0..c {
            let mut v = d[at(x, z)];
            if x > 0 {
                v = v.min(d[at(x - 1, z)] + a);
            }
            if z > 0 {
                v = v.min(d[at(x, z - 1)] + a);
            }
            if x > 0 && z > 0 {
                v = v.min(d[at(x - 1, z - 1)] + b);
            }
            if x + 1 < c && z > 0 {
                v = v.min(d[at(x + 1, z - 1)] + b);
            }
            d[at(x, z)] = v;
        }
    }
    for z in (0..r).rev() {
        for x in (0..c).rev() {
            let mut v = d[at(x, z)];
            if x + 1 < c {
                v = v.min(d[at(x + 1, z)] + a);
            }
            if z + 1 < r {
                v = v.min(d[at(x, z + 1)] + a);
            }
            if x + 1 < c && z + 1 < r {
                v = v.min(d[at(x + 1, z + 1)] + b);
            }
            if x > 0 && z + 1 < r {
                v = v.min(d[at(x - 1, z + 1)] + b);
            }
            d[at(x, z)] = v;
        }
    }
    // Distance from a land cell center to the water's edge, not to the next cell center.
    d.iter()
        .map(|&v| {
            if v > 0.0 {
                (v - g.cell * 0.5).max(0.5)
            } else {
                0.0
            }
        })
        .collect()
}

/// A widened line piece: ends and half width.
type Seg = ((f32, f32), (f32, f32), f32);
/// Polygon and line ids in one bucket.
type Bucket = (Vec<usize>, Vec<usize>);

/// Polygons and widened lines in buckets for quick "is this ground blocked?".
struct Blocker {
    polys: Vec<Vec<(f32, f32)>>,
    segs: Vec<Seg>,
    buckets: HashMap<(i32, i32), Bucket>,
}

impl Blocker {
    fn new(polys: &Array<PackedVector2Array>, lines: &Array<PackedVector3Array>) -> Self {
        let mut b = Blocker {
            polys: Vec::new(),
            segs: Vec::new(),
            buckets: HashMap::new(),
        };
        for p in polys.iter_shared() {
            let pts: Vec<(f32, f32)> = p.as_slice().iter().map(|v| (v.x, v.y)).collect();
            if pts.len() >= 3 {
                let (lo, hi) = bbox(&pts, 0.0);
                b.add(lo, hi, true);
                b.polys.push(pts);
            }
        }
        for l in lines.iter_shared() {
            for w in l.as_slice().windows(2) {
                let (p, q) = ((w[0].x, w[0].y), (w[1].x, w[1].y));
                let half = w[0].z.max(w[1].z);
                let (lo, hi) = bbox(&[p, q], half);
                b.add(lo, hi, false);
                b.segs.push((p, q, half));
            }
        }
        b
    }

    fn add(&mut self, lo: (f32, f32), hi: (f32, f32), poly: bool) {
        let id = if poly {
            self.polys.len()
        } else {
            self.segs.len()
        };
        for bz in (lo.1 / BUCKET).floor() as i32..=(hi.1 / BUCKET).floor() as i32 {
            for bx in (lo.0 / BUCKET).floor() as i32..=(hi.0 / BUCKET).floor() as i32 {
                let e = self.buckets.entry((bx, bz)).or_default();
                if poly { e.0.push(id) } else { e.1.push(id) }
            }
        }
    }

    fn hit(&self, x: f32, z: f32) -> bool {
        let Some((ps, ss)) = self
            .buckets
            .get(&((x / BUCKET).floor() as i32, (z / BUCKET).floor() as i32))
        else {
            return false;
        };
        ps.iter()
            .any(|&i| crate::water::works::shape::inside(&self.polys[i], x, z))
            || ss.iter().any(|&i| {
                let (a, b, half) = self.segs[i];
                let (dx, dz) = (b.0 - a.0, b.1 - a.1);
                let t = (((x - a.0) * dx + (z - a.1) * dz) / (dx * dx + dz * dz).max(1e-9))
                    .clamp(0.0, 1.0);
                (x - a.0 - dx * t).powi(2) + (z - a.1 - dz * t).powi(2) <= half * half
            })
    }
}

fn bbox(pts: &[(f32, f32)], grow: f32) -> ((f32, f32), (f32, f32)) {
    let mut lo = (f32::INFINITY, f32::INFINITY);
    let mut hi = (f32::NEG_INFINITY, f32::NEG_INFINITY);
    for p in pts {
        lo = (lo.0.min(p.0 - grow), lo.1.min(p.1 - grow));
        hi = (hi.0.max(p.0 + grow), hi.1.max(p.1 + grow));
    }
    (lo, hi)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn water_distance_grows_away_from_the_shore() {
        let h = vec![0.0; 10 * 4];
        let g = Grid {
            heights: &h,
            cols: 10,
            rows: 4,
            ox: 0.0,
            oz: 0.0,
            cell: 8.0,
        };
        let mut w = vec![0u8; 40];
        for z in 0..4 {
            w[z * 10] = 1;
        }
        let d = water_distance(&g, &w);
        assert_eq!(d[0], 0.0);
        assert!(
            (d[1] - 4.0).abs() < 1e-4,
            "next cell: half a cell to the edge"
        );
        assert!((d[5] - 36.0).abs() < 1e-4);
        assert!(d.windows(2).take(9).all(|p| p[1] >= p[0]));
    }
}
