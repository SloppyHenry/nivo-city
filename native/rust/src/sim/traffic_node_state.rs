//! What the AI cars send out ([`TrafficSimNative`]): state per car for the display and the
//! packed cars for guests.

use godot::prelude::*;

use super::node::{near, q, q_xz, q_yaw};
use super::traffic_node::{STRIDE, TrafficSimNative};

#[godot_api(secondary)]
impl TrafficSimNative {
    /// How often a stuck car had to leave a junction through the others ([`super::way_out`]).
    #[func]
    fn ways_out(&self) -> i64 {
        self.sim.as_ref().map_or(0, |s| s.way_out.used)
    }

    /// [`STRIDE`] values per car: x, lane height, z, heading x, heading z, speed, brake, computed,
    /// ghost, heading angle, then with road surface height, rotation.x, rotation.z (otherwise NAN),
    /// front wheel steering angle (`follow::Follow`), damage and dents ([`Damage::values`]).
    #[func]
    fn state(&self) -> PackedFloat32Array {
        let Some(sim) = &self.sim else {
            return PackedFloat32Array::new();
        };
        let net = &sim.net;
        let mut out = Vec::with_capacity(sim.drivers.len() * STRIDE);
        for (i, ((d, &moved), f)) in
            (sim.drivers.iter().zip(&sim.moved).zip(&sim.follow)).enumerate()
        {
            let (mut p, mut h) = (nudged(sim, i, f.center(), f.heading()), f.heading());
            let mut yaw = libm::atan2(h[0] as f64, h[1] as f64);
            let knocked = sim.wrecks[i].is_some().then(|| sim.pose(i));
            if let Some(k) = knocked {
                (p, h, yaw) = (k.at, [k.yaw.sin(), k.yaw.cos()], k.yaw as f64);
            }
            let lane = d.height(net) as f64;
            let floor = super::station_runs::floor(sim, i);
            let mut pose = match floor {
                Some(y) if sim.road.is_empty() => [y, 0.0, 0.0],
                None if sim.road.is_empty() => [f64::NAN; 3],
                _ => (sim.road).pose(p, yaw, lane, floor.unwrap_or(lane + sim.road_offset)),
            };
            if let Some(k) = knocked {
                if sim.road.is_empty() {
                    pose = [lane, 0.0, 0.0];
                }
                pose[0] += k.lift as f64;
                pose[2] += k.roll as f64;
            }
            out.extend_from_slice(&[
                p[0],
                d.height(net),
                p[1],
                h[0],
                h[1],
                d.speed as f32,
                d.braking as u8 as f32,
                moved as u8 as f32,
                d.ghost as u8 as f32,
                yaw as f32,
                pose[0] as f32,
                pose[1] as f32,
                pose[2] as f32,
                f.steer,
            ]);
            out.extend_from_slice(&sim.damage[i].values());
        }
        PackedFloat32Array::from(out)
    }

    /// Cars for `TrafficFeed` in the format of `TrafficCodec.pack` (count u16, 10 bytes
    /// per car, the last one [`super::traffic_signals::flags`]): all within `radius` of `at` (xz), with `all` every one.
    #[func]
    fn pack_near(&self, at: Vector2, radius: f32, all: bool) -> PackedByteArray {
        let Some(sim) = &self.sim else {
            return PackedByteArray::from(vec![0u8, 0]);
        };
        let net = &sim.net;
        let mut body = Vec::new();
        let mut n: u16 = 0;
        for (i, (d, f)) in sim.drivers.iter().zip(&sim.follow).enumerate() {
            let (mut p, h) = (nudged(sim, i, f.center(), f.heading()), f.heading());
            let mut yaw = libm::atan2(h[0] as f64, h[1] as f64) as f32;
            if sim.wrecks[i].is_some() {
                let k = sim.pose(i);
                (p, yaw) = (k.at, k.yaw);
            }
            if !all && !near(at, p[0], p[1], radius) {
                continue;
            }
            let lane = d.height(net) as f64;
            let floor = super::station_runs::floor(sim, i);
            let y = if sim.road.is_empty() {
                floor.unwrap_or(lane)
            } else {
                let rest = floor.unwrap_or(lane + sim.road_offset);
                sim.road.pose(p, yaw as f64, lane, rest)[0]
            } as f32;
            body.extend_from_slice(&(d.id as u16).to_le_bytes());
            for v in [q_xz(p[0]), q_xz(p[1]), q(y)] {
                body.extend_from_slice(&v.to_le_bytes());
            }
            body.push(q_yaw(yaw));
            body.push(super::traffic_signals::flags(sim, i));
            n += 1;
        }
        let mut out = n.to_le_bytes().to_vec();
        out.extend(body);
        PackedByteArray::from(out)
    }
}

/// Centre `p` of car `i` with its sideways shift within the lane ([`super::traffic_react`]).
fn nudged(sim: &super::traffic::TrafficSim, i: usize, p: [f32; 2], h: [f32; 2]) -> [f32; 2] {
    let k = sim.signals.get(i).map_or(0.0, |s| s.nudge);
    [p[0] + h[1] * k, p[1] - h[0] * k]
}
