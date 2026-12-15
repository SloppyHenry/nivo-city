//! Godot binding of the car simulation.

use std::sync::Arc;

use godot::prelude::*;

use super::gate::Gate;
use super::lights::Timing;
use super::rng::GodotRng;
use super::road::RoadGrid;
use super::router::LaneRouter;
use super::traffic::TrafficSim;

use super::node::{near, net_from, q, q_xz, q_yaw};

/// All AI cars in Rust (`VehicleTraffic` with [code]TrafficSim[/code]).
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct TrafficSimNative {
    sim: Option<TrafficSim>,
}

/// Werte je Auto in [`TrafficSimNative::state`].
const STRIDE: usize = 14;

#[godot_api]
impl TrafficSimNative {
    #[constant]
    const STRIDE: i32 = STRIDE as i32;

    /// Network (like `LaneSimNative.load_net`), router goals and state of the shared random generator.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn setup(
        &mut self,
        points: Array<PackedVector3Array>,
        kinds: PackedInt32Array,
        speeds: PackedFloat64Array,
        next: Array<PackedInt32Array>,
        attrs: PackedInt32Array,
        goals: PackedInt32Array,
        rng_state: i64,
    ) {
        let net = Arc::new(net_from(points, kinds, speeds, next, attrs));
        let router = LaneRouter::with_goals(net.clone(), goals.to_vec());
        self.sim = Some(TrafficSim::new(
            net,
            router,
            GodotRng::with_state(rng_state as u64),
        ));
    }

    /// Lights: per vehicle light junction and axis, plus the times.
    #[func]
    fn set_lights(
        &mut self,
        inter: PackedInt32Array,
        axes: PackedInt32Array,
        timing: PackedFloat64Array,
    ) {
        let sim = self.sim.as_mut().unwrap();
        sim.lights.approach_intersection = inter.to_vec();
        sim.lights.approach_axis = axes.to_vec();
        let t = timing.as_slice();
        sim.lights.timing = Timing {
            green: t[0],
            yellow: t[1],
            all_red: t[2],
        };
    }

    /// Conflicts of the junctions without a light (`JunctionGate.conflicts`).
    #[func]
    fn set_gate(&mut self, links: PackedInt32Array, hits: Array<PackedInt32Array>) {
        let sim = self.sim.as_mut().unwrap();
        sim.gate = Gate::default();
        for (k, h) in hits.iter_shared().enumerate() {
            sim.gate.conflicts.insert(links[k], h.to_vec());
        }
    }

    /// Up to `count` cars; returns the colour index per new car.
    #[func]
    fn spawn(&mut self, count: i64, colors: i32) -> PackedInt32Array {
        PackedInt32Array::from(
            self.sim
                .as_mut()
                .unwrap()
                .spawn(count.max(0) as usize, colors),
        )
    }

    #[func]
    fn remove(&mut self, i: i64) {
        self.sim.as_mut().unwrap().remove(i as usize);
    }

    /// Body length of car `i` in m (buses), for gaps and stop lines.
    #[func]
    fn set_length(&mut self, i: i64, length: f64) {
        if let Some(d) = self
            .sim
            .as_mut()
            .and_then(|s| s.drivers.get_mut(i as usize))
        {
            d.length = length.max(1.0);
        }
    }

    #[func]
    fn count(&self) -> i64 {
        self.sim.as_ref().map_or(0, |s| s.drivers.len() as i64)
    }

    /// Cars in the camera view do not jump (`LaneDriver.watched`).
    #[func]
    fn set_watched(&mut self, watched: PackedByteArray) {
        let sim = self.sim.as_mut().unwrap();
        for (d, &w) in sim.drivers.iter_mut().zip(watched.as_slice()) {
            d.watched = w != 0;
        }
    }

    /// One step: cycle time per junction, occupied crossings, level per car, obstacles.
    #[func]
    fn step(
        &mut self,
        delta: f64,
        light_times: PackedFloat64Array,
        crosswalks: PackedByteArray,
        levels: PackedByteArray,
        extra: PackedVector2Array,
        now_ms: i64,
    ) {
        let sim = self.sim.as_mut().unwrap();
        sim.lights.times = light_times.to_vec();
        sim.crosswalks = crosswalks.as_slice().iter().map(|&b| b != 0).collect();
        let extra: Vec<[f32; 2]> = extra.as_slice().iter().map(|v| [v.x, v.y]).collect();
        sim.step(delta, levels.as_slice(), &extra, now_ms);
    }

    /// Road surface from all drivable areas (corners, indices); `offset` = `StreetMesher.Y_OFFSET`.
    #[func]
    fn set_road(&mut self, verts: PackedVector3Array, indices: PackedInt32Array, offset: f64) {
        let sim = self.sim.as_mut().unwrap();
        let v: Vec<[f32; 3]> = verts.as_slice().iter().map(|p| [p.x, p.y, p.z]).collect();
        sim.road = RoadGrid::new(&v, indices.as_slice());
        sim.road_offset = offset;
    }

    /// [`STRIDE`] values per car: x, lane height, z, heading x, heading z, speed, brake, computed,
    /// ghost, heading angle, then with road surface height, rotation.x, rotation.z (otherwise NAN),
    /// front wheel steering angle (`follow::Follow`).
    #[func]
    fn state(&self) -> PackedFloat32Array {
        let Some(sim) = &self.sim else {
            return PackedFloat32Array::new();
        };
        let net = &sim.net;
        let mut out = Vec::with_capacity(sim.drivers.len() * STRIDE);
        for ((d, &moved), f) in sim.drivers.iter().zip(&sim.moved).zip(&sim.follow) {
            let p = f.center();
            let h = f.heading();
            let yaw = libm::atan2(h[0] as f64, h[1] as f64);
            let lane = d.height(net) as f64;
            let pose = if sim.road.is_empty() {
                [f64::NAN; 3]
            } else {
                sim.road.pose(p, yaw, lane, lane + sim.road_offset)
            };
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
        }
        PackedFloat32Array::from(out)
    }

    /// Cars for `TrafficFeed` in the format of `TrafficCodec.pack` (count u16, 9 bytes
    /// per car): all within `radius` of `at` (xz), with `all` every one.
    #[func]
    fn pack_near(&self, at: Vector2, radius: f32, all: bool) -> PackedByteArray {
        let Some(sim) = &self.sim else {
            return PackedByteArray::from(vec![0u8, 0]);
        };
        let net = &sim.net;
        let mut body = Vec::new();
        let mut n: u16 = 0;
        for (d, f) in sim.drivers.iter().zip(&sim.follow) {
            let p = f.center();
            if !all && !near(at, p[0], p[1], radius) {
                continue;
            }
            let h = f.heading();
            let yaw = libm::atan2(h[0] as f64, h[1] as f64) as f32;
            let lane = d.height(net) as f64;
            let y = if sim.road.is_empty() {
                lane
            } else {
                sim.road.pose(p, yaw as f64, lane, lane + sim.road_offset)[0]
            } as f32;
            body.extend_from_slice(&(d.id as u16).to_le_bytes());
            for v in [q_xz(p[0]), q_xz(p[1]), q(y)] {
                body.extend_from_slice(&v.to_le_bytes());
            }
            body.push(q_yaw(yaw));
            n += 1;
        }
        let mut out = n.to_le_bytes().to_vec();
        out.extend(body);
        PackedByteArray::from(out)
    }

    /// Test helper: per car piece, distance travelled and speed (f64).
    #[func]
    fn lane_state(&self) -> PackedFloat64Array {
        let Some(sim) = &self.sim else {
            return PackedFloat64Array::new();
        };
        let v: Vec<f64> = sim
            .drivers
            .iter()
            .flat_map(|d| [d.piece as f64, d.s, d.speed])
            .collect();
        PackedFloat64Array::from(v)
    }

    /// Lane changes started since the start (`LaneShift.total`).
    #[func]
    fn shifts(&self) -> i64 {
        self.sim.as_ref().map_or(0, |s| s.shifts)
    }
}
