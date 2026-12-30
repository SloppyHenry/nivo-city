//! Godot binding of the crowd simulation.

use godot::prelude::*;

use super::crowd::{Crowd, Graph};
use super::crowd_dogs;
use super::crowd_groups;
use super::crowd_hit;

use super::lights::Timing;
use super::rng::GodotRng;

/// All citizens in Rust (`CitizenSpawner` with [code]CrowdSimNative[/code]).
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct CrowdSimNative {
    pub(super) crowd: Option<Crowd>,
    /// Places worked out and not in use yet.
    pub(super) planned_places: Option<Vec<super::crowd_places::Place>>,
}

/// Werte je Person in [`CrowdSimNative::state`].
pub(super) const CROWD_STRIDE: usize = 27;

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

    /// Sidewalk band ([`super::crowd_way`]): height of the street surface and free half
    /// width of the sidewalk per node (same order as the nodes of `setup`).
    #[func]
    fn set_walkway(&mut self, heights: PackedFloat32Array, room: PackedFloat32Array) {
        if let Some(c) = self.crowd.as_mut() {
            c.set_way(heights.to_vec(), room.to_vec());
        }
    }

    /// Roadways ([`super::crowd_roads::Roads`]), six numbers per piece; before `set_places`.
    #[func]
    fn set_roads(&mut self, data: PackedFloat32Array) {
        if let Some(c) = self.crowd.as_mut() {
            c.places.roads = super::crowd_roads::Roads::new(data.as_slice());
        }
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

    /// Lamps, trunks, benches … as Vector3(x, z, radius): people walk around them.
    #[func]
    fn set_props(&mut self, points: PackedVector3Array) {
        if let Some(c) = self.crowd.as_mut() {
            let v = points.as_slice();
            c.props = crowd_dogs::Posts::new(v.iter().map(|p| [p.x, p.y]).collect());
            c.prop_radii = v.iter().map(|p| p.z).collect();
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
}
