//! Citizens like `CitizenBrain` and `Citizen` (src/world/citizens/): walk on the sidewalk
//! graph, cross only on pedestrian green, occupying the crossing while doing so; companions
//! follow their leader. Plus kerb lift and turning as in `Citizen._present`.
//! Profiles, bodies and dog stay in GDScript.

use std::collections::{HashMap, HashSet};

use super::crowd_dogs::{self, Dog, Posts};
use super::crowd_social::{self, Social};
use super::lights::{Light, Timing, vehicle_light};
use super::rng::GodotRng;

pub const ARRIVE_EPSILON: f64 = 0.001;
pub const PAUSE_CHANCE: f64 = 0.12;
pub const PAUSE_TIME: (f64, f64) = (1.0, 3.5);
pub const TURN_SPEED: f64 = 10.0;
pub const LIFT_SPEED: f64 = 4.0;
const COARSE: u8 = 1;
const SLEEP: u8 = 2;
const COARSE_EVERY: u64 = 4;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum State {
    Walk,
    Wait,
    Cross,
    Pause,
}

/// Gehweg-Graph (`SidewalkGraph`).
#[derive(Default)]
pub struct Graph {
    pub nodes: Vec<[f32; 2]>,
    pub neighbors: Vec<Vec<i32>>,
    pub crossings: HashMap<(i32, i32), i32>,
    pub sidewalk_y: f64,
}

impl Graph {
    fn crossing_between(&self, a: i32, b: i32) -> i32 {
        *self.crossings.get(&(a.min(b), a.max(b))).unwrap_or(&-1)
    }

    fn edge_length(&self, a: i32, b: i32) -> f64 {
        let (p, q) = (self.nodes[a as usize], self.nodes[b as usize]);
        let (x, y) = (p[0] - q[0], p[1] - q[1]);
        (x * x + y * y).sqrt() as f64
    }

    fn pick_next(&self, current: i32, previous: i32, rng: &mut GodotRng) -> i32 {
        let nb = &self.neighbors[current as usize];
        let options: Vec<i32> = nb.iter().copied().filter(|&n| n != previous).collect();
        if options.is_empty() {
            return if nb.is_empty() { current } else { previous };
        }
        options[rng.randi_range(0, options.len() as i32 - 1) as usize]
    }
}

/// Crossings: junction and axis of the street being crossed, plus who is on it.
#[derive(Default)]
pub struct Crosswalks {
    pub intersection: Vec<i32>,
    pub road_axis: Vec<i32>,
    pub occupants: Vec<HashSet<i64>>,
}

/// Pedestrian lights like `TrafficPhaseModel.can_pedestrian_start`.
#[derive(Default)]
pub struct PedLights {
    pub timing: Timing,
    pub flash: f64,
    pub times: Vec<f64>,
}

impl PedLights {
    fn walk_remaining(&self, time: f64, road_axis: i32) -> f64 {
        let green_axis = if road_axis == 0 { 1 } else { 0 };
        if vehicle_light(&self.timing, time, green_axis) != Light::Green {
            return 0.0;
        }
        let half = self.timing.green + self.timing.yellow + self.timing.all_red;
        let t = if time < half { time } else { time - half };
        self.timing.green - t
    }

    fn can_start(&self, cw: &Crosswalks, k: i32, needed: f64) -> bool {
        let k = k as usize;
        let Some(&time) = self.times.get(cw.intersection[k] as usize) else {
            return false;
        };
        let rest = self.walk_remaining(time, cw.road_axis[k]);
        // walk_state == WALK: time left above the blink time.
        rest > 0.0 && rest > self.flash && rest >= needed
    }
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
    pub pause_left: f64,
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
}

fn norm(v: [f32; 2]) -> [f32; 2] {
    let l2 = v[0] * v[0] + v[1] * v[1];
    if l2 != 0.0 {
        let l = l2.sqrt();
        [v[0] / l, v[1] / l]
    } else {
        v
    }
}

fn len(v: [f32; 2]) -> f32 {
    (v[0] * v[0] + v[1] * v[1]).sqrt()
}

fn move_toward(from: f64, to: f64, delta: f64) -> f64 {
    if (to - from).abs() <= delta {
        to
    } else {
        from + (to - from).signum() * delta
    }
}

/// `lerp_angle` as in Godot (f64), result as f32 (node rotation).
fn lerp_angle(from: f64, to: f64, w: f64) -> f32 {
    let tau = std::f64::consts::TAU;
    let diff = (to - from) % tau;
    let dist = (2.0 * diff) % tau - diff;
    (from + dist * w) as f32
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
    frame: u64,
}

/// What one person's step needs from the city.
struct Ctx<'a> {
    graph: &'a Graph,
    cw: &'a mut Crosswalks,
    lights: &'a PedLights,
    rng: &'a mut GodotRng,
}

impl Walker {
    fn choose_next(&mut self, c: &mut Ctx) {
        let next = c.graph.pick_next(self.current, self.previous, c.rng);
        self.target = next;
        self.pending = c.graph.crossing_between(self.current, next);
    }

    fn begin_leg(&mut self, c: &mut Ctx) -> State {
        self.choose_next(c);
        if self.pending >= 0 {
            State::Wait
        } else {
            State::Walk
        }
    }

    fn step_toward(&mut self, delta: f64, c: &Ctx) -> bool {
        self.moving = true;
        let dest = c.graph.nodes[self.target as usize];
        let dir = [dest[0] - self.pos[0], dest[1] - self.pos[1]];
        let dist = len(dir) as f64;
        if dist > ARRIVE_EPSILON {
            self.heading = norm(dir);
        }
        let travel = self.speed * self.soc.pace * delta;
        if dist <= travel {
            self.pos = dest;
            return true;
        }
        let n = norm(dir);
        let t = travel as f32;
        self.pos = [self.pos[0] + n[0] * t, self.pos[1] + n[1] * t];
        false
    }

    fn face_target(&mut self, c: &Ctx) {
        let d = c.graph.nodes[self.target as usize];
        let dir = [d[0] - self.pos[0], d[1] - self.pos[1]];
        if len(dir) as f64 > ARRIVE_EPSILON {
            self.heading = norm(dir);
        }
    }

    fn arrive(&mut self) {
        self.previous = self.current;
        self.current = self.target;
    }

    fn enter(&mut self, s: State, c: &mut Ctx) {
        match s {
            State::Walk => self.moving = true,
            State::Pause => {
                self.moving = false;
                self.pause_left = c.rng.randf_range(PAUSE_TIME.0, PAUSE_TIME.1);
            }
            State::Wait => {
                self.moving = false;
                self.face_target(c);
            }
            State::Cross => {
                self.moving = true;
                self.cw_id = self.pending;
                c.cw.occupants[self.pending as usize].insert(self.id);
            }
        }
    }

    fn exit(&mut self, c: &mut Ctx) {
        if self.state == State::Cross && self.cw_id >= 0 {
            c.cw.occupants[self.cw_id as usize].remove(&self.id);
        }
    }

    fn transition(&mut self, to: State, c: &mut Ctx) {
        self.exit(c);
        self.state = to;
        self.enter(to, c);
    }

    /// Gehirn-Schritt (`CitizenBrain.update`).
    fn think(&mut self, delta: f64, c: &mut Ctx) {
        match self.state {
            State::Walk => {
                if !self.step_toward(delta, c) {
                    return;
                }
                self.arrive();
                let next = self.begin_leg(c);
                let pause = c.rng.randf() < PAUSE_CHANCE;
                self.transition(if pause { State::Pause } else { next }, c);
            }
            State::Pause => {
                self.pause_left -= delta;
                if self.pause_left <= 0.0 {
                    let next = self.begin_leg(c);
                    self.transition(next, c);
                }
            }
            State::Wait => {
                let needed = c.graph.edge_length(self.current, self.target) / self.speed;
                if c.lights.can_start(c.cw, self.pending, needed) {
                    self.transition(State::Cross, c);
                }
            }
            State::Cross => {
                if !self.step_toward(delta, c) {
                    return;
                }
                c.cw.occupants[self.pending as usize].remove(&self.id);
                self.arrive();
                let next = self.begin_leg(c);
                self.transition(next, c);
            }
        }
    }

    /// `Citizen._present` without body and dog.
    fn present(&mut self, delta: f64, before: [f32; 2], sidewalk_y: f64) {
        self.moved = len([before[0] - self.pos[0], before[1] - self.pos[1]]);
        let ziel = if self.state == State::Cross {
            0.0
        } else {
            sidewalk_y
        };
        self.ground_y = move_toward(self.ground_y, ziel, LIFT_SPEED * delta);
        let to = (self.heading[0] as f64).atan2(self.heading[1] as f64);
        self.yaw = lerp_angle(self.yaw as f64, to, (TURN_SPEED * delta).min(1.0));
    }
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
            frame: 0,
        }
    }

    /// New person at `start` (`CitizenBrain.setup`); rolls the first leg.
    pub fn add(&mut self, id: i64, speed: f64, start: i32) {
        let w = self.fresh(id, speed, start);
        self.walkers.push(w);
    }

    /// Puts person `i` anew at node `start` (recycling far sleepers near the player).
    /// Companions and people on a crossing stay; false then.
    pub fn relocate(&mut self, i: usize, start: i32) -> bool {
        let Some(old) = self.walkers.get(i) else {
            return false;
        };
        if old.follow.is_some() || matches!(old.state, State::Cross | State::Wait) || start < 0 {
            return false;
        }
        if start as usize >= self.graph.nodes.len() {
            return false;
        }
        let (id, speed, dog) = (old.id, old.speed, old.dog.is_some());
        self.walkers[i] = self.fresh(id, speed, start);
        self.walkers[i].dog = dog.then(Dog::new);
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
            cw_id: -1,
            follow: None,
            ground_y: self.graph.sidewalk_y,
            yaw: 0.0,
            moved: 0.0,
            updated: true,
            soc: Social::default(),
            dog: None,
        };
        let mut c = Ctx {
            graph: &self.graph,
            cw: &mut self.cw,
            lights: &self.lights,
            rng: &mut self.rng,
        };
        let first = w.begin_leg(&mut c);
        w.state = first;
        w.enter(first, &mut c);
        w.yaw = (w.heading[0] as f64).atan2(w.heading[1] as f64) as f32;
        w
    }

    /// Person `i` follows `leader` with offset `off` (`Citizen.follow` + `advance(0)`).
    pub fn follow(&mut self, i: usize, leader: usize, off: [f32; 2]) {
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
        let mut c = Ctx {
            graph: &self.graph,
            cw: &mut self.cw,
            lights: &self.lights,
            rng: &mut self.rng,
        };
        let w = &mut self.walkers[i];
        let before = w.pos;
        w.think(delta, &mut c);
        w.present(delta, before, sidewalk_y);
    }

    /// One step of all people according to their level (if one is missing: full level).
    pub fn step(&mut self, delta: f64, levels: &[u8]) {
        let tick = self.frame.is_multiple_of(COARSE_EVERY);
        let run: Vec<bool> = (0..self.walkers.len())
            .map(|i| {
                let lvl = levels.get(i).copied().unwrap_or(0);
                !(lvl == SLEEP || (lvl == COARSE && !tick))
            })
            .collect();
        let bumpers = std::mem::take(&mut self.bumpers);
        crowd_social::step(self, delta, &run, &bumpers);
        crowd_dogs::step(self, delta, &run);
        self.bumpers = bumpers;
        for i in 0..self.walkers.len() {
            let lvl = levels.get(i).copied().unwrap_or(0);
            let run = run[i];
            self.walkers[i].updated = run;
            if run {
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

    /// Per crossing: occupied?
    pub fn occupied(&self) -> Vec<u8> {
        self.cw
            .occupants
            .iter()
            .map(|o| !o.is_empty() as u8)
            .collect()
    }
}
