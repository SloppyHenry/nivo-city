//! Citizens like `CitizenBrain` and `Citizen` (src/world/citizens/): walk on the sidewalk
//! graph, cross only on pedestrian green, occupying the crossing while doing so; companions
//! follow their leader. Plus kerb lift and turning as in `Citizen._present`.
//! Profiles, bodies and dog stay in GDScript.

use super::crowd_crowding::{Crowding, draw};
use super::crowd_dog_walk;
use super::crowd_dogs::{self, Dog, Posts};
pub use super::crowd_graph::{Crosswalks, Graph, PedLights};
use super::crowd_groups;
use super::crowd_hit::{self, Car, Hit};
use super::crowd_places::Places;
use super::crowd_routine::{self, Resident};
use super::crowd_social::{self, Social};
use super::crowd_visits::{self, Visit};
use super::crowd_walker::Ctx;
use super::rng::GodotRng;

pub const ARRIVE_EPSILON: f64 = 0.001;
pub const TURN_SPEED: f64 = 10.0;
pub const LIFT_SPEED: f64 = 4.0;
const COARSE: u8 = 1;
const SLEEP: u8 = 2;
const COARSE_EVERY: u64 = 4;
/// Every this many frames the people are counted for [`Crowding`].
const CROWDING_EVERY: u64 = 30;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum State {
    Walk,
    Wait,
    Cross,
    /// Kept for the numbering of `brain_info`; people no longer stop at nodes on a whim.
    Pause,
}

#[derive(Clone, Debug)]
pub struct Walker {
    pub id: i64,
    pub pos: [f32; 2],
    pub heading: [f32; 2],
    pub moving: bool,
    pub speed: f64,
    pub state: State,
    pub current: i32,
    pub target: i32,
    pub previous: i32,
    pub pending: i32,
    /// Waiting at a light: time (s) still to let the row ahead go first once it is green.
    pub pause_left: f64,
    /// Kerb node whose waiting spot this person holds (-1 none), and the spot.
    pub kerb: i32,
    pub wait_spot: [f32; 2],
    /// Point across the street walked to instead of the node ([`super::crowd_kerb::aim`]).
    pub aim: Option<[f32; 2]>,
    /// People in the group this person leads (1 = alone).
    pub party: u8,
    /// Walking faster over a crossing too wide for the green (1 = normal).
    pub hurry: f64,
    pub cw_id: i32,
    /// Companion: leader and offset (sideways, forward).
    pub follow: Option<(usize, [f32; 2])>,
    pub ground_y: f64,
    /// `rotation.y` of the node (stored as f32).
    pub yaw: f32,
    /// Distance walked in the last step (for the walk animation).
    pub moved: f32,
    pub updated: bool,
    /// Making room, greeting, stumbling ([`crowd_social`]).
    pub soc: Social,
    /// The dog on the leash, if any ([`crowd_dogs`]).
    pub dog: Option<Dog>,
    /// Stopping by a place ([`crowd_visits`]) and the time until looking around again.
    pub visit: Option<Visit>,
    pub visit_rest: f32,
    /// Nodes still to walk to the destination, last one next ([`super::crowd_route`]).
    pub route: Vec<i32>,
    /// Node the person is heading for (-1 = picks one freely).
    pub goal: i32,
    /// Standing aside for a chat, a look or the dog ([`super::crowd_chat`]), and the time
    /// (s) until looking around for something to look at again.
    pub stop: Option<super::crowd_chat::Stop>,
    pub look_rest: f32,
    /// Errand of a passer-by ([`super::crowd_trip`]); `None` until planned.
    pub trip: Option<super::crowd_trip::Trip>,
    /// Home, job and day plan ([`crowd_routine`]); `None` for passers-by.
    pub resident: Option<Resident>,
    /// Beyond the budget around the player ([`super::crowd_budget`]): not simulated.
    pub parked: bool,
    /// Jumping aside or knocked over by the player's car ([`super::crowd_hit`]).
    pub hit: Hit,
}

pub struct Crowd {
    pub graph: Graph,
    pub cw: Crosswalks,
    pub lights: PedLights,
    pub rng: GodotRng,
    pub walkers: Vec<Walker>,
    /// Players on foot (position, velocity xz) who bump people aside.
    pub bumpers: Vec<([f32; 2], [f32; 2])>,
    /// Trees and lamps the dogs mark.
    pub posts: Posts,
    /// Edge points of parked cars on the sidewalk side: people walk around them.
    pub cars: Posts,
    /// Shops, pubs, benches … people stop by ([`crowd_places`]).
    pub places: Places,
    /// People per patch, damping the draw of crowded spots.
    pub crowding: Crowding,
    /// The player's car while they drive, and the people it knocked out since last asked.
    pub car: Option<Car>,
    pub knocked: i64,
    /// Building walls thrown and dodging people stay out of.
    pub walls: super::walls::Walls,
    frame: u64,
}

impl Crowd {
    pub fn new(graph: Graph, rng: GodotRng) -> Self {
        Self {
            graph,
            cw: Crosswalks::default(),
            lights: PedLights::default(),
            rng,
            walkers: Vec::new(),
            bumpers: Vec::new(),
            posts: Posts::default(),
            cars: Posts::default(),
            places: Places::default(),
            crowding: Crowding::default(),
            car: None,
            knocked: 0,
            walls: Default::default(),
            frame: 0,
        }
    }

    /// New person at `start` (`CitizenBrain.setup`); rolls the first leg.
    pub fn add(&mut self, id: i64, speed: f64, start: i32) {
        // Hurried people walk a bit faster, strollers slower ([`super::crowd_traits`]).
        let speed = speed * super::crowd_traits::of(id).speed_factor();
        let w = self.fresh(id, speed, start);
        self.walkers.push(w);
    }

    /// Puts person `i` anew at node `start` (recycling far sleepers near the player).
    /// Companions and people on a crossing stay; false then.
    pub fn relocate(&mut self, i: usize, start: i32) -> bool {
        let Some(old) = self.walkers.get(i) else {
            return false;
        };
        if old.resident.is_some() {
            return false; // residents live their day; they are not recycled
        }
        self.reset(i, start)
    }

    /// Puts person `i` at node `start`, keeping dog and resident (not while crossing).
    pub(super) fn reset(&mut self, i: usize, start: i32) -> bool {
        let old = &self.walkers[i];
        if old.follow.is_some() || old.state == State::Cross || start < 0 {
            return false;
        }
        if start as usize >= self.graph.nodes.len() {
            return false;
        }
        let (id, speed, dog) = (old.id, old.speed, old.dog.is_some());
        let resident = old.resident.clone();
        crowd_visits::cancel(self, i);
        self.free_kerb(i);
        super::crowd_chat::cancel(self, i);
        self.walkers[i] = self.fresh(id, speed, start);
        self.walkers[i].dog = dog.then(Dog::new);
        self.walkers[i].resident = resident;
        true
    }

    fn fresh(&mut self, id: i64, speed: f64, start: i32) -> Walker {
        let mut w = Walker {
            id,
            pos: self.graph.nodes[start as usize],
            heading: [0.0, 1.0],
            moving: false,
            speed,
            state: State::Walk,
            current: start,
            target: 0,
            previous: -1,
            pending: -1,
            pause_left: 0.0,
            kerb: -1,
            wait_spot: [0.0, 0.0],
            aim: None,
            party: 1,
            hurry: 1.0,
            cw_id: -1,
            follow: None,
            ground_y: self.graph.sidewalk_y,
            yaw: 0.0,
            moved: 0.0,
            updated: true,
            soc: Social::default(),
            dog: None,
            visit: None,
            visit_rest: 0.0,
            route: Vec::new(),
            goal: -1,
            stop: None,
            look_rest: 0.0,
            trip: None,
            resident: None,
            parked: false,
            hit: Hit::default(),
        };
        let mut c = Ctx {
            graph: &self.graph,
            cw: &mut self.cw,
            lights: &self.lights,
            rng: &mut self.rng,
            pull: draw(&self.crowding, &self.places, &self.graph),
        };
        let first = w.begin_leg(&mut c);
        w.state = first;
        w.enter(first, &mut c);
        w.yaw = libm::atan2(w.heading[0] as f64, w.heading[1] as f64) as f32;
        w
    }

    /// Gives back the waiting spot person `i` holds at a kerb.
    pub(super) fn free_kerb(&mut self, i: usize) {
        let w = &mut self.walkers[i];
        if w.kerb >= 0 {
            self.cw.kerbs.give_back(w.kerb, w.id);
            w.kerb = -1;
        }
        if w.state == State::Wait && w.pending >= 0 {
            // A claim on the crossing made at green before stepping off.
            self.cw.occupants[w.pending as usize].remove(&w.id);
        }
    }

    /// Person `i` follows `leader` with offset `off` (`Citizen.follow` + `advance(0)`).
    pub fn follow(&mut self, i: usize, leader: usize, off: [f32; 2]) {
        crowd_visits::cancel(self, i);
        self.free_kerb(i);
        if self.walkers[i].follow.is_none() {
            self.walkers[leader].party = self.walkers[leader].party.saturating_add(1);
        }
        self.walkers[i].follow = Some((leader, off));
        self.walkers[i].speed = self.walkers[leader].speed;
        if self.walkers[i].dog.is_some() {
            self.walkers[i].dog = Some(Dog::new());
        }
        self.advance(i, 0.0);
    }

    /// `Citizen.advance` for person `i`.
    pub fn advance(&mut self, i: usize, delta: f64) {
        let sidewalk_y = self.graph.sidewalk_y;
        if let Some((leader, off)) = self.walkers[i].follow {
            let l = self.walkers[leader].clone();
            let w = &mut self.walkers[i];
            let h = l.heading;
            let side = [h[1], -h[0]];
            let before = w.pos;
            w.pos = [
                l.pos[0] + side[0] * off[0] + h[0] * off[1],
                l.pos[1] + side[1] * off[0] + h[1] * off[1],
            ];
            w.heading = h;
            w.moving = l.moving;
            w.ground_y = l.ground_y;
            w.present(delta, before, sidewalk_y);
            return;
        }
        if self.walkers[i].stop.is_some() {
            let w = &mut self.walkers[i];
            let before = w.pos;
            super::crowd_chat::walk(w, delta, &self.graph);
            w.present(delta, before, sidewalk_y);
            return;
        }
        if self.walkers[i].visit.is_some() {
            let w = &mut self.walkers[i];
            let before = w.pos;
            crowd_visits::walk(w, delta, &mut self.places, &self.graph);
            w.present(delta, before, sidewalk_y);
            return;
        }
        let mut c = Ctx {
            graph: &self.graph,
            cw: &mut self.cw,
            lights: &self.lights,
            rng: &mut self.rng,
            pull: draw(&self.crowding, &self.places, &self.graph),
        };
        let w = &mut self.walkers[i];
        let before = w.pos;
        w.think(delta, &mut c);
        w.present(delta, before, sidewalk_y);
    }

    /// One step of all people according to their level (if one is missing: full level).
    pub fn step(&mut self, delta: f64, levels: &[u8]) {
        if self.frame.is_multiple_of(CROWDING_EVERY) {
            let (walkers, graph, pull) = (&self.walkers, &self.graph, &self.places.pull);
            self.crowding.refresh(walkers, graph, pull);
        }
        let tick = self.frame.is_multiple_of(COARSE_EVERY);
        let run: Vec<bool> = (0..self.walkers.len())
            .map(|i| {
                let lvl = levels.get(i).copied().unwrap_or(0);
                !(lvl == SLEEP || (lvl == COARSE && !tick) || self.walkers[i].parked)
            })
            .collect();
        crowd_hit::step(self, delta, &run);
        let bumpers = std::mem::take(&mut self.bumpers);
        crowd_social::step(self, delta, &run, &bumpers);
        crowd_dogs::step(self, delta, &run);
        crowd_groups::shape(self, delta as f32, &run);
        super::crowd_chat::sync(self);
        self.places.count_coming(&self.walkers);
        crowd_routine::step(self, delta as f32, &run);
        super::crowd_trip::step(self, &run);
        crowd_visits::decide(self, delta as f32, &run);
        super::crowd_meet::look(self, delta as f32, &run);
        crowd_dog_walk::walk(self, delta as f32, &run);
        self.bumpers = bumpers;
        for i in 0..self.walkers.len() {
            let lvl = levels.get(i).copied().unwrap_or(0);
            let run = run[i];
            let held = self.walkers[i].hit.holds();
            self.walkers[i].updated = run || held;
            if run && !held {
                let dt = if lvl == COARSE {
                    delta * COARSE_EVERY as f64
                } else {
                    delta
                };
                self.advance(i, dt);
            }
        }
        self.frame += 1;
    }

    /// One of `nodes` for someone to appear at ([`Crowding::pick`]); -1 if empty.
    pub fn pick_busy(&mut self, nodes: &[i32]) -> i32 {
        let (graph, pull) = (&self.graph, &self.places.pull);
        self.crowding.pick(nodes, graph, pull, &mut self.rng)
    }

    /// Per crossing: occupied?
    pub fn occupied(&self) -> Vec<u8> {
        self.cw
            .occupants
            .iter()
            .map(|o| !o.is_empty() as u8)
            .collect()
    }
}
