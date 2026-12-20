//! Godot binding of the crowd simulation.

use godot::prelude::*;

use super::crowd::{Crowd, Graph, State as CrowdState};
use super::crowd_dogs;
use super::crowd_groups;
use super::crowd_hit;
use super::crowd_places;
use super::crowd_routine;
use super::crowd_social;
use super::crowd_visits;

use super::lights::Timing;
use super::rng::GodotRng;

use super::node::{near, q_xz, q_yaw};
/// All citizens in Rust (`CitizenSpawner` with [code]CrowdSimNative[/code]).
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct CrowdSimNative {
    crowd: Option<Crowd>,
}

/// Werte je Person in [`CrowdSimNative::state`].
const CROWD_STRIDE: usize = 25;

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
            .is_some_and(|c| c.bring(i as usize, start))
    }

    /// People wanted within `radius` of `at` now, and people out and about there
    /// ([`crate::sim::crowd_budget`]).
    #[func]
    fn budget(&self, at: Vector2, radius: f32) -> Vector2i {
        self.crowd.as_ref().map_or(Vector2i::ZERO, |c| {
            let at = [at.x, at.y];
            Vector2i::new(
                c.budget(at, radius) as i32,
                c.active_near(at, radius) as i32,
            )
        })
    }

    /// Parks person `i` and companions (invisible, not simulated); false if not allowed.
    #[func]
    fn park(&mut self, i: i64) -> bool {
        self.crowd.as_mut().is_some_and(|c| c.park(i as usize))
    }

    /// Per person: 1 if parked.
    #[func]
    fn parked(&self) -> PackedByteArray {
        self.crowd.as_ref().map_or(PackedByteArray::new(), |c| {
            PackedByteArray::from_iter(c.walkers.iter().map(|w| w.parked as u8))
        })
    }

    #[func]
    fn follow(&mut self, i: i64, leader: i64, offset: Vector2) {
        let c = self.crowd.as_mut().unwrap();
        c.follow(i as usize, leader as usize, [offset.x, offset.y]);
    }

    /// Places people stop by: model names and `x, z, facing x, facing z` per model
    /// (buildings, street furniture, park pieces); unknown models are skipped.
    #[func]
    fn set_places(&mut self, models: PackedStringArray, data: PackedFloat32Array) {
        let Some(c) = self.crowd.as_mut() else {
            return;
        };
        for i in 0..c.walkers.len() {
            crowd_visits::cancel(c, i);
        }
        let names: Vec<String> = models.as_slice().iter().map(|m| m.to_string()).collect();
        let list = crowd_visits::places(&names, data.as_slice(), &c.graph);
        c.places = crowd_places::Places::new(list, &c.graph, c.places.hours);
        // New map or city changed: homes and jobs anew from what stands there now.
        for i in 0..c.walkers.len() {
            crowd_routine::assign(c, i);
        }
    }

    /// Gives about `share` (0..1) of the people a home, a job and a day plan; returns how many.
    #[func]
    fn make_residents(&mut self, share: f32) -> i64 {
        self.crowd
            .as_mut()
            .map_or(0, |c| crowd_routine::make_residents(c, share) as i64)
    }

    /// Per person: routine index (-1 = passer-by), current place (-1 = walking around).
    #[func]
    fn resident_info(&self) -> PackedInt32Array {
        let mut out = Vec::new();
        if let Some(c) = self.crowd.as_ref() {
            for w in &c.walkers {
                let r = w.resident.as_ref();
                out.push(r.map_or(-1, |r| r.routine as i32));
                out.push(r.map_or(-1, |r| r.place));
            }
        }
        PackedInt32Array::from(out)
    }

    /// Time of day in hours: shops by day, pubs at night.
    #[func]
    fn set_hours(&mut self, hours: f32) {
        if let Some(c) = self.crowd.as_mut() {
            c.places.set_hours(hours, &c.graph);
        }
    }

    /// Number of known places (for tests and measurements).
    #[func]
    fn place_count(&self) -> i64 {
        self.crowd
            .as_ref()
            .map_or(0, |c| c.places.list.len() as i64)
    }

    /// Per place kind (order of `Kind`): number of places, then people at them now.
    #[func]
    fn place_stats(&self) -> PackedInt32Array {
        const KINDS: usize = crowd_places::Kind::Doorstep as usize + 1;
        let mut out = vec![0; KINDS * 2];
        if let Some(c) = self.crowd.as_ref() {
            for p in &c.places.list {
                out[p.kind as usize] += 1;
                out[KINDS + p.kind as usize] += p.users as i32;
            }
        }
        PackedInt32Array::from(out)
    }

    /// Every place as kind, spot x, spot z (for measurements).
    #[func]
    fn place_spots(&self) -> PackedFloat32Array {
        let mut out = Vec::new();
        if let Some(c) = self.crowd.as_ref() {
            for p in &c.places.list {
                out.extend_from_slice(&[p.kind as u8 as f32, p.spot[0], p.spot[1]]);
            }
        }
        PackedFloat32Array::from(out)
    }

    /// One of `spots` (sidewalk nodes), busy ones much more likely: where people reappear.
    #[func]
    fn pick_spot(&mut self, spots: PackedInt32Array) -> i32 {
        let Some(c) = self.crowd.as_mut() else {
            return -1;
        };
        c.pick_busy(spots.as_slice())
    }

    /// A start node for a new person: anywhere, busy ones much more likely.
    #[func]
    fn spawn_node(&mut self) -> i32 {
        let Some(c) = self.crowd.as_mut() else {
            return -1;
        };
        let all: Vec<i32> = (0..c.graph.nodes.len() as i32).collect();
        c.pick_busy(&all)
    }

    /// Plans the groups in Rust and lets companions follow; leader index per person
    /// (-1 = leads themselves).
    #[func]
    fn form_groups(&mut self, count: i64) -> PackedInt32Array {
        let c = self.crowd.as_mut().unwrap();
        PackedInt32Array::from(crowd_groups::form(c, count as usize))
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
            if w.parked || !near(at, w.pos[0], w.pos[1], radius) {
                continue;
            }
            let lead = w.follow.map_or(w, |(l, _)| &c.walkers[l]);
            let flags = lead.moving as u8
                | (((lead.state == CrowdState::Cross) as u8) << 1)
                | (((w.soc.greet_left > 0.0) as u8) << 2)
                | (((w.soc.stumble_left > 0.0) as u8) << 3)
                | ((w.dog.as_ref().is_some_and(|d| d.bark_left > 0.0) as u8) << 4)
                | if w.hit.code() == 2 {
                    192
                } else {
                    pose_flags(crowd_visits::pose(c, i).0)
                };
            let o = crowd_social::offset(c, i);
            body.extend_from_slice(&(i as u16).to_le_bytes());
            body.extend_from_slice(&q_xz(w.pos[0] + o[0]).to_le_bytes());
            body.extend_from_slice(&q_xz(w.pos[1] + o[1]).to_le_bytes());
            body.push(q_yaw(if w.hit.holds() { w.hit.yaw } else { w.yaw }));
            body.push(flags);
            n += 1;
        }
        let mut out = n.to_le_bytes().to_vec();
        out.extend(body);
        PackedByteArray::from(out)
    }

    /// The player's car this frame: position (xz), facing, velocity (m/s). People jump out of
    /// its way or are knocked out.
    #[func]
    fn set_car(&mut self, at: Vector2, yaw: f32, vel: Vector2) {
        if let Some(c) = self.crowd.as_mut() {
            c.car = Some(crowd_hit::Car {
                at: [at.x, at.y],
                yaw,
                vel: [vel.x, vel.y],
            });
        }
    }

    /// Adds one building footprint (xz ring) to the walls thrown people stay out of.
    #[func]
    fn add_wall(&mut self, poly: PackedVector2Array) {
        if let Some(c) = self.crowd.as_mut() {
            let pts: Vec<[f32; 2]> = poly.as_slice().iter().map(|v| [v.x, v.y]).collect();
            c.walls.add(&pts);
        }
    }

    /// true once walls were handed in.
    #[func]
    fn has_walls(&self) -> bool {
        self.crowd.as_ref().is_some_and(|c| !c.walls.is_empty())
    }

    /// Nobody drives any more.
    #[func]
    fn clear_car(&mut self) {
        if let Some(c) = self.crowd.as_mut() {
            c.car = None;
        }
    }

    /// People knocked out since the last call.
    #[func]
    fn take_knocked(&mut self) -> i64 {
        self.crowd
            .as_mut()
            .map_or(0, |c| std::mem::take(&mut c.knocked))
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

    /// Parked cars as Vector3(x, z, yaw) (kerb on the right of the facing, `parken.rs`):
    /// people walk around the part on the sidewalk.
    #[func]
    fn set_parked_cars(&mut self, poses: PackedVector3Array) {
        if let Some(c) = self.crowd.as_mut() {
            c.cars = crowd_dogs::Posts::new(super::crowd_cars::edge_points(
                poses.as_slice().iter().map(|v| [v.x, v.y, v.z]),
            ));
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

    /// Diagnosis per person: state (0 walk, 1 wait, 2 cross, 3 pause), visiting a place
    /// (place kind index or -1), resident (0/1), companion (0/1), goal node, current node.
    #[func]
    fn brain_info(&self) -> PackedInt32Array {
        let Some(c) = &self.crowd else {
            return PackedInt32Array::new();
        };
        let mut out = Vec::with_capacity(c.walkers.len() * 6);
        for w in &c.walkers {
            let visit = w
                .visit
                .as_ref()
                .map_or(-1, |v| c.places.list[v.place].kind as i32);
            out.extend_from_slice(&[
                w.state as i32,
                visit,
                w.resident.is_some() as i32,
                w.follow.is_some() as i32,
                w.goal,
                w.current,
            ]);
        }
        PackedInt32Array::from(out)
    }

    /// Per person: x, z, ground height, rotation, heading x, heading z, walking, crossing,
    /// distance, computed, greeting time left, greeting yaw, stumble time left, stumble yaw,
    /// dog act (0 walk, 1 sniff, 2 mark), dog x, z, bark time left,
    /// pose at a place (0 none, 1 stand, 2 sit, 3 inside, 4 bend, 5 talk, 6 eat, 7 look),
    /// facing yaw there,
    /// hit (0 none, 1 jumping aside, 2 knocked out, 3 up again), lying (0 upright, 1 flat),
    /// way of getting up (0 none, 1 over the knees, 2 from a wall, 3 dazed), how far along (0..1),
    /// daze of the first steps after (1 right after, 0 steady).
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
            let held = w.hit.holds();
            out.extend_from_slice(&[
                w.pos[0] + o[0],
                w.pos[1] + o[1],
                w.ground_y as f32 + if held { w.hit.lift } else { 0.0 },
                if held { w.hit.yaw } else { w.yaw },
                w.heading[0],
                w.heading[1],
                if held {
                    (w.hit.phase == crowd_hit::Phase::Back) as u8 as f32
                } else {
                    w.moving as u8 as f32
                },
                (lead.state == CrowdState::Cross) as u8 as f32,
                w.moved,
                w.updated as u8 as f32,
                s.greet_left,
                libm::atan2f(s.greet_dir[0], s.greet_dir[1]),
                s.stumble_left,
                libm::atan2f(s.stumble_vel[0], s.stumble_vel[1]),
            ]);
            let d = w.dog.clone().unwrap_or_default();
            out.extend_from_slice(&[d.act as u8 as f32, d.pos[0], d.pos[1], d.bark_left]);
            let (pose, face) = if w.hit.sits() {
                // Slumped on the ground against a wall, back to it.
                let y = w.hit.yaw;
                (crowd_places::Pose::Sit, [y.sin(), y.cos()])
            } else {
                crowd_visits::pose(c, i)
            };
            out.extend_from_slice(&[pose as u8 as f32, libm::atan2f(face[0], face[1])]);
            out.extend_from_slice(&[w.hit.code() as f32, if held { w.hit.tilt } else { 0.0 }]);
            let (rise, k) = w.hit.rise();
            out.extend_from_slice(&[rise as f32, k, w.hit.daze()]);
        }
        PackedFloat32Array::from(out)
    }
}

/// Pose at a place for guests: 32 inside, 64 seated, 96 bent down; with 128 set:
/// 0 talking, 32 eating, 96 looking at something (64 is knocked out).
fn pose_flags(p: crowd_places::Pose) -> u8 {
    match p {
        crowd_places::Pose::Inside => 32,
        crowd_places::Pose::Sit => 64,
        crowd_places::Pose::Bend => 96,
        crowd_places::Pose::Talk => 128,
        crowd_places::Pose::Eat => 160,
        crowd_places::Pose::Look => 224,
        _ => 0,
    }
}
