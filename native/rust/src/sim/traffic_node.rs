//! Godot binding of the car simulation.

use std::sync::Arc;

use godot::prelude::*;

use super::car_damage::Damage;
use super::gate::Gate;
use super::lights::Timing;
use super::rng::GodotRng;
use super::road::RoadGrid;
use super::router::LaneRouter;
use super::traffic::TrafficSim;

use super::node::net_from;

/// All AI cars in Rust (`VehicleTraffic` with [code]TrafficSim[/code]).
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct TrafficSimNative {
    pub(super) sim: Option<TrafficSim>,
}

/// Werte je Auto in [`TrafficSimNative::state`].
pub(super) const STRIDE: usize = 24;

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

    /// Vehicle type of car `i` and its model's length, width, wheelbase and track (m):
    /// sets its mass, size for crashes, how quickly it pulls away and brakes.
    #[func]
    fn set_build(&mut self, i: i64, typ: GString, size: PackedFloat32Array) {
        let v = size.as_slice();
        if v.len() < 4 {
            return;
        }
        if let Some(s) = self.sim.as_mut() {
            let size = [v[0] as f64, v[1] as f64, v[2] as f64, v[3] as f64];
            s.set_build(i as usize, &typ.to_string(), size);
        }
    }

    /// Per car: pitch and roll of the body on its springs (`rotation.x`, `rotation.z`).
    #[func]
    fn tilts(&self) -> PackedFloat32Array {
        self.sim.as_ref().map_or(PackedFloat32Array::new(), |s| {
            PackedFloat32Array::from(s.tilts())
        })
    }

    /// Like `ram` for a body of `half` (half width, half length in m) and `mass` (kg):
    /// returns closing speed, the hitter's velocity change (x, z) and turn rate change.
    #[func]
    fn ram_by(
        &mut self,
        at: Vector2,
        yaw: f32,
        vel: Vector2,
        half: Vector2,
        mass: f32,
    ) -> PackedFloat32Array {
        let hitter = super::traffic_wreck::Hitter {
            half: [half.x, half.y],
            mass: mass.max(100.0),
        };
        let r = self.sim.as_mut().map_or(Default::default(), |s| {
            s.ram_by([at.x, at.y], yaw, [vel.x, vel.y], None, hitter)
        });
        PackedFloat32Array::from(vec![r.closing, r.dv[0], r.dv[1], r.spin])
    }

    /// Centres (x, z) of the cars parked at the kerb; driven around ([`super::swerve`]).
    #[func]
    fn set_parked(&mut self, points: PackedVector2Array) {
        if let Some(sim) = self.sim.as_mut() {
            let p: Vec<[f32; 2]> = points.as_slice().iter().map(|v| [v.x, v.y]).collect();
            sim.parked = super::swerve::Parked::new(&p);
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

    /// The player's car at `at` (xz) facing `yaw`, moving with `vel` (m/s): knocks every AI car
    /// away it drives into. Returns the hardest closing speed (m/s), 0 without a hit.
    #[func]
    fn ram(&mut self, at: Vector2, yaw: f32, vel: Vector2) -> f32 {
        self.sim
            .as_mut()
            .map_or(0.0, |s| s.ram([at.x, at.y], yaw, [vel.x, vel.y], None))
    }

    /// Damage and dents of the player's car ([`Damage::values`]).
    #[func]
    fn player_damage(&self) -> PackedFloat32Array {
        self.sim.as_ref().map_or(PackedFloat32Array::new(), |s| {
            PackedFloat32Array::from(s.player_damage.values().to_vec())
        })
    }

    /// The player got into another car.
    #[func]
    fn repair_player(&mut self) {
        if let Some(s) = self.sim.as_mut() {
            s.player_damage = Damage::default();
        }
    }

    /// Per car: 0 on its lane, 1 knocked off and lying, 2 knocked off and still tumbling.
    #[func]
    fn knocked(&self) -> PackedByteArray {
        let Some(sim) = &self.sim else {
            return PackedByteArray::new();
        };
        PackedByteArray::from_iter(
            (sim.wrecks.iter()).map(|w| w.map_or(0, |w| 1 + u8::from(w.flying()))),
        )
    }

    /// Adds one building footprint (xz ring) to the walls sliding wrecks stop at.
    #[func]
    fn add_wall(&mut self, poly: PackedVector2Array) {
        if let Some(s) = self.sim.as_mut() {
            let pts: Vec<[f32; 2]> = poly.as_slice().iter().map(|v| [v.x, v.y]).collect();
            s.walls.add(&pts);
        }
    }

    /// Lamps, trunks, benches … as Vector3(x, z, radius): sliding wrecks stop at them.
    #[func]
    fn add_props(&mut self, points: PackedVector3Array) {
        if let Some(s) = self.sim.as_mut() {
            for p in points.as_slice() {
                let (x, z, r) = (p.x, p.y, p.z);
                s.walls.add(&[
                    [x - r, z - r],
                    [x + r, z - r],
                    [x + r, z + r],
                    [x - r, z + r],
                ]);
            }
        }
    }

    /// true once walls were handed in.
    #[func]
    fn has_walls(&self) -> bool {
        self.sim.as_ref().is_some_and(|s| !s.walls.is_empty())
    }

    /// A wall pushed knocked car `i` to `to` (xz).
    #[func]
    fn bounce(&mut self, i: i64, to: Vector2) {
        if let Some(s) = self.sim.as_mut() {
            s.bounce(i as usize, [to.x, to.y]);
        }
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

    /// Emergency jumps of all cars since the start (stuck too long, end of the road).
    #[func]
    fn respawns(&self) -> i64 {
        self.sim
            .as_ref()
            .map_or(0, |s| s.drivers.iter().map(|d| d.respawns).sum())
    }

    /// Lane changes started since the start (`LaneShift.total`).
    #[func]
    fn shifts(&self) -> i64 {
        self.sim.as_ref().map_or(0, |s| s.shifts)
    }
}
