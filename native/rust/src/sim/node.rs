//! Godot binding of the simulation: `LaneSimNative` holds the lane network and router in Rust.
//! GDScript hands over the fully built `LaneNet` once ([`LaneSimNative::load_net`]).

use std::sync::Arc;

use godot::prelude::*;

use super::lanes::{Kind, LaneNet, Piece};
use super::rng::GodotRng;
use super::router::LaneRouter;

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct LaneSimNative {
    net: Arc<LaneNet>,
    router: Option<LaneRouter>,
}

#[godot_api]
impl LaneSimNative {
    /// Takes over the pieces: per piece points, kind (0 lane, 1 turn path), speed, successors
    /// and `[light, cw_in, cw_out, side, src]`.
    #[func]
    fn load_net(
        &mut self,
        points: Array<PackedVector3Array>,
        kinds: PackedInt32Array,
        speeds: PackedFloat64Array,
        next: Array<PackedInt32Array>,
        attrs: PackedInt32Array,
    ) {
        self.net = Arc::new(net_from(points, kinds, speeds, next, attrs));
        self.router = None;
    }

    /// Router with the goals from GDScript (`LaneRouter.goals`).
    #[func]
    fn set_goals(&mut self, goals: PackedInt32Array) {
        self.router = Some(LaneRouter::with_goals(self.net.clone(), goals.to_vec()));
    }

    #[func]
    fn piece_count(&self) -> i64 {
        self.net.pieces.len() as i64
    }

    #[func]
    fn piece_length(&self, i: i64) -> f32 {
        self.net.pieces[i as usize].length
    }

    #[func]
    fn point_at(&self, i: i64, s: f64) -> Vector3 {
        let p = self.net.point_at(i as usize, s);
        Vector3::new(p[0], p[1], p[2])
    }

    #[func]
    fn heading_at(&self, i: i64, s: f64) -> Vector2 {
        let h = self.net.heading_at(i as usize, s);
        Vector2::new(h[0], h[1])
    }

    /// Remaining distances to goal `goal` (only after [`Self::set_goals`]).
    #[func]
    fn distances(&self, goal: i32) -> PackedFloat32Array {
        match &self.router {
            Some(r) => PackedFloat32Array::from(r.distances(goal).as_slice()),
            None => PackedFloat32Array::new(),
        }
    }

    /// Test helper: `n` triples (randf, randi_range(0, 9), randf_range(0.85, 1.0)) from `seed`.
    #[func]
    fn rng_probe(seed: i64, n: i64) -> PackedFloat64Array {
        let mut rng = GodotRng::new(seed as u64);
        let mut out = PackedFloat64Array::new();
        for _ in 0..n {
            out.push(rng.randf());
            out.push(rng.randi_range(0, 9) as f64);
            out.push(rng.randf_range(0.85, 1.0));
        }
        out
    }
}

/// Lane network from the arrays of `LaneSim.create` / `TrafficSim.create`.
pub(super) fn net_from(
    points: Array<PackedVector3Array>,
    kinds: PackedInt32Array,
    speeds: PackedFloat64Array,
    next: Array<PackedInt32Array>,
    attrs: PackedInt32Array,
) -> LaneNet {
    let mut pieces = Vec::with_capacity(kinds.len());
    for (i, pts) in points.iter_shared().enumerate() {
        let kind = if kinds[i] == 0 {
            Kind::Lane
        } else {
            Kind::Link
        };
        let pts: Vec<[f32; 3]> = pts.as_slice().iter().map(|v| [v.x, v.y, v.z]).collect();
        let mut p = Piece::new(kind, pts, speeds[i]);
        p.next = next.at(i).as_slice().to_vec();
        let a = &attrs.as_slice()[i * 5..i * 5 + 5];
        (p.light, p.cw_in, p.cw_out, p.side, p.src) = (a[0], a[1], a[2], a[3], a[4]);
        pieces.push(p);
    }
    LaneNet { pieces }
}
/// `TrafficCodec._q`: position on a 2 cm grid as i16.
pub(super) fn q(v: f32) -> i16 {
    ((v as f64) / 0.02).round().clamp(-32768.0, 32767.0) as i16
}

/// `TrafficCodec._q` with `STEP_XZ`: ground position on a 10 cm grid (±3276 m).
pub(super) fn q_xz(v: f32) -> i16 {
    ((v as f64) / 0.1).round().clamp(-32768.0, 32767.0) as i16
}

/// `TrafficCodec._yaw`: Blick in 256 Stufen.
pub(super) fn q_yaw(yaw: f32) -> u8 {
    ((yaw as f64) / std::f64::consts::TAU * 256.0)
        .round()
        .rem_euclid(256.0) as u8
}

pub(super) fn near(a: Vector2, x: f32, z: f32, radius: f32) -> bool {
    let (dx, dz) = (x - a.x, z - a.y);
    (dx * dx + dz * dz).sqrt() <= radius
}
