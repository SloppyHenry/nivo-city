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
pub use super::crowd_person::{State, Walker};
use super::crowd_places::Places;
use super::crowd_routine;
use super::crowd_social::{self, Social};
use super::crowd_visits;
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
    /// Lamps, trunks, benches … on the sidewalk and the radius (m) of each point.
    pub props: Posts,
    pub prop_radii: Vec<f32>,
    /// Shops, pubs, benches … people stop by ([`crowd_places`]).
    pub places: Places,
    /// People per patch, damping the draw of crowded spots.
    pub crowding: Crowding,
    /// The player's car while they drive, and the people it knocked out since last asked.
    pub car: Option<Car>,
    pub knocked: i64,
    /// The AI cars near by ([`super::traffic_people::poses`]); they brake for people.
    pub traffic: Vec<Car>,
    /// Building walls thrown and dodging people stay out of.
    pub walls: super::walls::Walls,
    /// Events in the street people react to ([`super::crowd_react`]).
    pub senses: super::crowd_senses::Senses,
    /// Players' relationships with residents ([`super::bewohner`]).
    pub regards: super::bewohner::Regards,
    /// Rare street events around the players ([`super::street_events`]).
    pub events: super::street_events::Planner,
    /// Jobs players do for people ([`super::wishes`]) and emergency calls.
    pub wishes: super::wishes::Wishes,
    pub services: super::services::Services,
    /// The sidewalk as an area: heights and width ([`super::crowd_way`]).
    pub way: super::crowd_way::Walkway,
    /// Water of the map for whoever falls into it, and stairs and ladders out of it: x, z and
    /// how high above the water (m) they lead ([`super::crowd_water`]).
    pub water: Option<super::crowd_water::Water>,
    pub exits: Vec<[f32; 3]>,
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
            props: Posts::default(),
            prop_radii: Vec::new(),
            places: Places::default(),
            crowding: Crowding::default(),
            car: None,
            knocked: 0,
            traffic: Vec::new(),
            walls: Default::default(),
            senses: Default::default(),
            regards: Default::default(),
            events: Default::default(),
            wishes: Default::default(),
            services: Default::default(),
            way: Default::default(),
            water: None,
            exits: Vec::new(),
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
        if old.resident.is_some() || !old.mood.free() {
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
        let (resident, opens_at, party) = (old.resident.clone(), old.mood.opens_at, old.party);
        crowd_visits::cancel(self, i);
        self.free_kerb(i);
        super::crowd_chat::cancel(self, i);
        self.walkers[i] = self.fresh(id, speed, start);
        self.walkers[i].dog = dog.then(Dog::new);
        self.walkers[i].resident = resident;
        self.walkers[i].mood.opens_at = opens_at;
        self.walkers[i].party = party;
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
            ground_y: self.graph.sidewalk_y + self.base(self.graph.nodes[start as usize]),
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
            react: Default::default(),
            mood: Default::default(),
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
        super::crowd_fight::recover(self, delta as f32);
        super::crowd_react::step(self, delta as f32, &run);
        super::crowd_weather::step(self, delta as f32, &run);
        super::crowd_night::step(self, delta as f32, &run);
        let bumpers = std::mem::take(&mut self.bumpers);
        super::crowd_hold::step(self, delta as f32, &run);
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
}
