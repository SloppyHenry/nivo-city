//! Godot binding of the simulation: `LaneSimNative` holds the lane network and router in Rust.
//! GDScript hands over the fully built `LaneNet` once ([`LaneSimNative::load_net`]).

use std::sync::Arc;

use godot::prelude::*;

use super::crowd::{Crowd, Graph, State as CrowdState};
use super::crowd_dogs;
use super::crowd_social;
use super::gate::Gate;
use super::lanes::{Kind, LaneNet, Piece};
use super::lights::Timing;
use super::rng::GodotRng;
use super::road::RoadGrid;
use super::router::LaneRouter;
use super::traffic::TrafficSim;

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
fn net_from(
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

/// All AI cars in Rust (`VehicleTraffic` with [code]TrafficSim[/code]).
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct TrafficSimNative {
    sim: Option<TrafficSim>,
}

/// Werte je Auto in [`TrafficSimNative::state`].
const STRIDE: usize = 13;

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
    /// ghost, heading angle, then with road surface height, rotation.x, rotation.z (otherwise NAN).
    #[func]
    fn state(&self) -> PackedFloat32Array {
        let Some(sim) = &self.sim else {
            return PackedFloat32Array::new();
        };
        let net = &sim.net;
        let mut out = Vec::with_capacity(sim.drivers.len() * STRIDE);
        for (d, &moved) in sim.drivers.iter().zip(&sim.moved) {
            let p = d.position(net);
            let h = d.heading(net);
            let yaw = (h[0] as f64).atan2(h[1] as f64);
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
        for d in &sim.drivers {
            let p = d.position(net);
            if !all && !near(at, p[0], p[1], radius) {
                continue;
            }
            let h = d.heading(net);
            let yaw = (h[0] as f64).atan2(h[1] as f64) as f32;
            let lane = d.height(net) as f64;
            let y = if sim.road.is_empty() {
                lane
            } else {
                sim.road.pose(p, yaw as f64, lane, lane + sim.road_offset)[0]
            } as f32;
            body.extend_from_slice(&(d.id as u16).to_le_bytes());
            for v in [q(p[0]), q(p[1]), q(y)] {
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

/// All citizens in Rust (`CitizenSpawner` with [code]CrowdSimNative[/code]).
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct CrowdSimNative {
    crowd: Option<Crowd>,
}

/// Werte je Person in [`CrowdSimNative::state`].
const CROWD_STRIDE: usize = 18;

#[godot_api]
impl CrowdSimNative {
    #[constant]
    const STRIDE: i32 = CROWD_STRIDE as i32;

    /// Sidewalk graph: nodes, neighbours, crossing edges (a, b, crossing each), kerb height.
    #[func]
    fn setup(
        &mut self,
        nodes: PackedVector2Array,
        neighbors: Array<PackedInt32Array>,
        crossings: PackedInt32Array,
        sidewalk_y: f64,
    ) {
        let mut g = Graph {
            nodes: nodes.as_slice().iter().map(|v| [v.x, v.y]).collect(),
            neighbors: neighbors.iter_shared().map(|n| n.to_vec()).collect(),
            crossings: Default::default(),
            sidewalk_y,
        };
        for t in crossings.as_slice().as_chunks::<3>().0 {
            g.crossings.insert((t[0].min(t[1]), t[0].max(t[1])), t[2]);
        }
        self.crowd = Some(Crowd::new(g, GodotRng::new(0)));
    }

    /// Crossings (junction, street axis) and light times including blink time.
    #[func]
    fn set_crosswalks(
        &mut self,
        inter: PackedInt32Array,
        axes: PackedInt32Array,
        timing: PackedFloat64Array,
    ) {
        let c = self.crowd.as_mut().unwrap();
        c.cw.intersection = inter.to_vec();
        c.cw.road_axis = axes.to_vec();
        c.cw.occupants = vec![Default::default(); inter.len()];
        let t = timing.as_slice();
        c.lights.timing = Timing {
            green: t[0],
            yellow: t[1],
            all_red: t[2],
        };
        c.lights.flash = t[3];
    }

    /// State of the shared random generator (GDScript rolls the profiles in between).
    #[func]
    fn rng_state(&self) -> i64 {
        self.crowd.as_ref().unwrap().rng.state() as i64
    }

    #[func]
    fn set_rng_state(&mut self, state: i64) {
        self.crowd.as_mut().unwrap().rng = GodotRng::with_state(state as u64);
    }

    #[func]
    fn add(&mut self, id: i64, speed: f64, start: i32) {
        self.crowd.as_mut().unwrap().add(id, speed, start);
    }

    /// Puts person `i` anew at node `start`; false for companions and people crossing.
    #[func]
    fn relocate(&mut self, i: i64, start: i32) -> bool {
        self.crowd
            .as_mut()
            .is_some_and(|c| c.relocate(i as usize, start))
    }

    #[func]
    fn follow(&mut self, i: i64, leader: i64, offset: Vector2) {
        let c = self.crowd.as_mut().unwrap();
        c.follow(i as usize, leader as usize, [offset.x, offset.y]);
    }

    #[func]
    fn count(&self) -> i64 {
        self.crowd.as_ref().map_or(0, |c| c.walkers.len() as i64)
    }

    #[func]
    fn step(&mut self, delta: f64, light_times: PackedFloat64Array, levels: PackedByteArray) {
        let c = self.crowd.as_mut().unwrap();
        c.lights.times = light_times.to_vec();
        c.step(delta, levels.as_slice());
    }

    /// Only person `i` takes a step (`Citizen.advance` from outside, tests).
    #[func]
    fn advance_one(&mut self, i: i64, delta: f64, light_times: PackedFloat64Array) {
        let c = self.crowd.as_mut().unwrap();
        c.lights.times = light_times.to_vec();
        c.advance(i as usize, delta);
    }

    /// People for `TrafficFeed` in the format of `TrafficCodec.pack` (count u16, 8 bytes
    /// per person): all within `radius` of `at`; flags like `Citizen.mirror_flags`.
    #[func]
    fn pack_near(&self, at: Vector2, radius: f32) -> PackedByteArray {
        let Some(c) = &self.crowd else {
            return PackedByteArray::from(vec![0u8, 0]);
        };
        let mut body = Vec::new();
        let mut n: u16 = 0;
        for (i, w) in c.walkers.iter().enumerate() {
            if !near(at, w.pos[0], w.pos[1], radius) {
                continue;
            }
            let lead = w.follow.map_or(w, |(l, _)| &c.walkers[l]);
            let flags = lead.moving as u8
                | (((lead.state == CrowdState::Cross) as u8) << 1)
                | (((w.soc.greet_left > 0.0) as u8) << 2)
                | (((w.soc.stumble_left > 0.0) as u8) << 3)
                | ((w.dog.as_ref().is_some_and(|d| d.bark_left > 0.0) as u8) << 4);
            let o = crowd_social::offset(c, i);
            body.extend_from_slice(&(i as u16).to_le_bytes());
            body.extend_from_slice(&q(w.pos[0] + o[0]).to_le_bytes());
            body.extend_from_slice(&q(w.pos[1] + o[1]).to_le_bytes());
            body.push(q_yaw(w.yaw));
            body.push(flags);
            n += 1;
        }
        let mut out = n.to_le_bytes().to_vec();
        out.extend(body);
        PackedByteArray::from(out)
    }

    /// Per crossing 1 if someone is on it.
    #[func]
    fn occupied(&self) -> PackedByteArray {
        PackedByteArray::from(self.crowd.as_ref().map_or(Vec::new(), |c| c.occupied()))
    }

    /// Person `i` walks a dog (or not).
    #[func]
    fn set_dog(&mut self, i: i64, on: bool) {
        if let Some(w) = self
            .crowd
            .as_mut()
            .and_then(|c| c.walkers.get_mut(i as usize))
        {
            w.dog = on.then(crowd_dogs::Dog::new);
        }
    }

    /// Trees and lamps (xz) the dogs can mark.
    #[func]
    fn set_posts(&mut self, points: PackedVector2Array) {
        if let Some(c) = self.crowd.as_mut() {
            c.posts =
                crowd_dogs::Posts::new(points.as_slice().iter().map(|v| [v.x, v.y]).collect());
        }
    }

    /// Players on foot who bump people aside: positions and velocities (xz).
    #[func]
    fn set_bumpers(&mut self, pos: PackedVector2Array, vel: PackedVector2Array) {
        if let Some(c) = self.crowd.as_mut() {
            c.bumpers = pos
                .as_slice()
                .iter()
                .zip(vel.as_slice())
                .map(|(p, v)| ([p.x, p.y], [v.x, v.y]))
                .collect();
        }
    }

    /// Per person: x, z, ground height, rotation, heading x, heading z, walking, crossing,
    /// distance, computed, greeting time left, greeting yaw, stumble time left, stumble yaw,
    /// dog act (0 walk, 1 sniff, 2 mark), dog target x, z, bark time left.
    #[func]
    fn state(&self) -> PackedFloat32Array {
        let Some(c) = &self.crowd else {
            return PackedFloat32Array::new();
        };
        let mut out = Vec::with_capacity(c.walkers.len() * CROWD_STRIDE);
        for (i, w) in c.walkers.iter().enumerate() {
            let lead = w.follow.map_or(w, |(l, _)| &c.walkers[l]);
            let o = crowd_social::offset(c, i);
            let s = &w.soc;
            out.extend_from_slice(&[
                w.pos[0] + o[0],
                w.pos[1] + o[1],
                w.ground_y as f32,
                w.yaw,
                w.heading[0],
                w.heading[1],
                w.moving as u8 as f32,
                (lead.state == CrowdState::Cross) as u8 as f32,
                w.moved,
                w.updated as u8 as f32,
                s.greet_left,
                s.greet_dir[0].atan2(s.greet_dir[1]),
                s.stumble_left,
                s.stumble_vel[0].atan2(s.stumble_vel[1]),
            ]);
            let d = w.dog.clone().unwrap_or_default();
            out.extend_from_slice(&[d.act as u8 as f32, d.target[0], d.target[1], d.bark_left]);
        }
        PackedFloat32Array::from(out)
    }
}

/// `TrafficCodec._q`: position on a 2 cm grid as i16.
fn q(v: f32) -> i16 {
    ((v as f64) / 0.02).round().clamp(-32768.0, 32767.0) as i16
}

/// `TrafficCodec._yaw`: Blick in 256 Stufen.
fn q_yaw(yaw: f32) -> u8 {
    ((yaw as f64) / std::f64::consts::TAU * 256.0)
        .round()
        .rem_euclid(256.0) as u8
}

fn near(a: Vector2, x: f32, z: f32, radius: f32) -> bool {
    let (dx, dz) = (x - a.x, z - a.y);
    (dx * dx + dz * dz).sqrt() <= radius
}
