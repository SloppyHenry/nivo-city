//! Road height and posing of the cars like `RoadHeight.height_at` and `CarPose.solve`
//! (src/world/vehicles/road_height.gd, car_pose.gd). The triangles come once from the
//! street meshes; in build mode cell by cell ([`RoadGrid::set_cell`]), again after each change.

use std::collections::HashMap;

/// Grid size (m) like `RoadHeight.BUCKET`.
const BUCKET: f64 = 4.0;
const BELOW: f64 = 2.5;
const ABOVE: f64 = 1.2;
const EDGE: f64 = 0.001;
/// `CarPose`: half track width, half wheelbase, hover and sink-in of a wheel (m).
const HALF_TRACK: f64 = 0.8;
const HALF_BASE: f64 = 1.3;
const MAX_HOVER: f64 = 0.14;
const MAX_SINK: f64 = 0.045;

type Tri = [[f32; 3]; 3];

#[derive(Default)]
pub struct RoadGrid {
    buckets: HashMap<(i32, i32), Vec<Tri>>,
    /// Still being filled cell by cell: counts as empty.
    pub open: bool,
}

fn bucket(v: f64) -> i32 {
    (v / BUCKET).floor() as i32
}

impl RoadGrid {
    /// Grid of corners and triangle indices (all drivable areas together).
    pub fn new(verts: &[[f32; 3]], indices: &[i32]) -> Self {
        let mut buckets: HashMap<(i32, i32), Vec<Tri>> = HashMap::new();
        for t in indices.as_chunks::<3>().0 {
            let tri = [
                verts[t[0] as usize],
                verts[t[1] as usize],
                verts[t[2] as usize],
            ];
            let xs = tri.map(|p| p[0] as f64);
            let zs = tri.map(|p| p[2] as f64);
            let lo = |a: [f64; 3]| a[0].min(a[1]).min(a[2]) - 0.01;
            let hi = |a: [f64; 3]| a[0].max(a[1]).max(a[2]) + 0.01;
            for bz in bucket(lo(zs))..=bucket(hi(zs)) {
                for bx in bucket(lo(xs))..=bucket(hi(xs)) {
                    buckets.entry((bx, bz)).or_default().push(tri);
                }
            }
        }
        Self {
            buckets,
            open: false,
        }
    }

    /// Without a surface yet, filled by [`Self::set_cell`] until `open` is cleared.
    pub fn opened() -> Self {
        Self {
            open: true,
            ..Default::default()
        }
    }

    pub fn is_empty(&self) -> bool {
        self.open || self.buckets.is_empty()
    }

    /// Replaces square cell `c` of `size` m (a multiple of the grid size) by the triangles
    /// `indices` of `verts`, which count only inside the cell.
    pub fn set_cell(&mut self, c: [i32; 2], size: f64, verts: &[[f32; 3]], indices: &[i32]) {
        let side = (size / BUCKET) as i32;
        let (x0, z0) = (c[0] * side, c[1] * side);
        for z in z0..z0 + side {
            for x in x0..x0 + side {
                self.buckets.remove(&(x, z));
            }
        }
        for (key, tris) in Self::new(verts, indices).buckets {
            if (x0..x0 + side).contains(&key.0) && (z0..z0 + side).contains(&key.1) {
                self.buckets.insert(key, tris);
            }
        }
    }

    /// Topmost driving surface at (x, z) near `near` (INF = topmost at all); NAN if none.
    pub fn height_at(&self, x: f64, z: f64, near: f64) -> f64 {
        let Some(tris) = self.buckets.get(&(bucket(x), bucket(z))) else {
            return f64::NAN;
        };
        let (lo, hi) = if near.is_infinite() {
            (f64::NEG_INFINITY, f64::INFINITY)
        } else {
            (near - BELOW, near + ABOVE)
        };
        let mut best = f64::NAN;
        for t in tris {
            let y = on_triangle(t, x, z);
            // like GDScript `not y <= best`: y wins even against NAN (no surface yet).
            if y >= lo && y <= hi && (best.is_nan() || y > best) {
                best = y;
            }
        }
        best
    }

    /// Height of the surface near `near` where another one lies above it (under a bridge); NAN
    /// on the topmost one and beside the street.
    pub fn level_below(&self, x: f64, z: f64, near: f64) -> f64 {
        let on = self.height_at(x, z, near);
        if self.height_at(x, z, f64::INFINITY) > on + ABOVE {
            on
        } else {
            f64::NAN
        }
    }

    /// `CarPose.solve`: (height of the car's centre, rotation.x, rotation.z); wheels without a surface
    /// stand on `rest`.
    pub fn pose(&self, at: [f32; 2], yaw: f64, near: f64, rest: f64) -> [f64; 3] {
        let f = [libm::sin(yaw) * HALF_BASE, libm::cos(yaw) * HALF_BASE];
        let s = [libm::cos(yaw) * HALF_TRACK, -libm::sin(yaw) * HALF_TRACK];
        let (ax, az) = (at[0] as f64, at[1] as f64);
        let mut h = [0f64; 4];
        let wheels = [(1.0, 1.0), (1.0, -1.0), (-1.0, 1.0), (-1.0, -1.0)];
        for (k, (a, b)) in wheels.iter().enumerate() {
            let x = ax + a * f[0] + b * s[0];
            let z = az + a * f[1] + b * s[1];
            let y = self.height_at(x, z, near);
            // GDScript stores the wheel heights in a PackedFloat32Array.
            h[k] = (if y.is_nan() { rest } else { y }) as f32 as f64;
        }
        let rise = (h[0] + h[1] - h[2] - h[3]) * 0.5;
        let lean = (h[0] + h[2] - h[1] - h[3]) * 0.5;
        let twist = (h[0] - h[1] - h[2] + h[3]).abs() * 0.25;
        let lift = twist.min(MAX_HOVER - twist).max(twist - MAX_SINK);
        let mid = (h[0] + h[1] + h[2] + h[3]) * 0.25 + lift;
        [
            mid,
            -libm::atan2(rise, HALF_BASE * 2.0),
            libm::atan2(lean, HALF_TRACK * 2.0),
        ]
    }
}

/// Height of the triangle plane at (x, z); NAN outside (`RoadHeight._on_triangle`).
fn on_triangle(t: &Tri, x: f64, z: f64) -> f64 {
    let [a, b, c] = t.map(|p| p.map(|v| v as f64));
    let det = (b[2] - c[2]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[2] - c[2]);
    if det.abs() < 1e-9 {
        return f64::NAN;
    }
    let u = ((b[2] - c[2]) * (x - c[0]) + (c[0] - b[0]) * (z - c[2])) / det;
    let v = ((c[2] - a[2]) * (x - c[0]) + (a[0] - c[0]) * (z - c[2])) / det;
    if u < -EDGE || v < -EDGE || u + v > 1.0 + EDGE {
        return f64::NAN;
    }
    u * a[1] + v * b[1] + (1.0 - u - v) * c[1]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cells_replace_only_themselves() {
        let floor = |y: f32| {
            [
                [-9.0, y, -9.0],
                [73.0, y, -9.0],
                [73.0, y, 73.0],
                [-9.0, y, 73.0],
            ]
        };
        let mut g = RoadGrid::opened();
        let quad = [0, 1, 2, 0, 2, 3];
        g.set_cell([0, 0], 32.0, &floor(1.0), &quad);
        g.set_cell([1, 0], 32.0, &floor(2.0), &quad);
        assert!(g.is_empty());
        g.open = false;
        assert!(!g.is_empty());
        g.set_cell([0, 0], 32.0, &floor(3.0), &quad);
        let y = |x: f64| g.height_at(x, 5.0, f64::INFINITY);
        assert_eq!((y(31.0), y(33.0)), (3.0, 2.0));
        assert!(y(-1.0).is_nan() && y(65.0).is_nan());
    }

    #[test]
    fn a_level_is_named_only_below_another_one() {
        let floor = |y: f32| [[-9.0, y, -9.0], [9.0, y, -9.0], [9.0, y, 9.0]];
        let v = [floor(0.5), floor(7.0)].concat();
        let g = RoadGrid::new(&v, &[0, 1, 2, 3, 4, 5]);
        assert_eq!(g.level_below(5.0, 0.0, 0.7), 0.5);
        assert!(g.level_below(5.0, 0.0, 7.0).is_nan(), "on the bridge");
        assert!(g.level_below(5.0, 0.0, 30.0).is_nan(), "nothing near it");
        assert!(g.level_below(50.0, 0.0, 0.0).is_nan(), "beside the street");
    }

    #[test]
    fn flat_and_tilted() {
        // Ramp along z: y = z * 0.1 over [-10, 10]².
        let v = [
            [-10.0, -1.0, -10.0],
            [10.0, -1.0, -10.0],
            [10.0, 1.0, 10.0],
            [-10.0, 1.0, 10.0],
        ];
        let g = RoadGrid::new(&v, &[0, 1, 2, 0, 2, 3]);
        assert!((g.height_at(0.0, 5.0, f64::INFINITY) - 0.5).abs() < 1e-6);
        assert!(g.height_at(50.0, 0.0, f64::INFINITY).is_nan());
        let p = g.pose([0.0, 0.0], 0.0, f64::INFINITY, 0.0);
        assert!(
            p[0].abs() < 1e-6 && p[1] < 0.0 && p[2].abs() < 1e-9,
            "{p:?}"
        );
    }
}
