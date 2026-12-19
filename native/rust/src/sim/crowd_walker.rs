//! One person's walk: route choice, crossing at lights, turning and ground lift.

use super::crowd::*;
use super::crowd_groups;
use super::crowd_kerb;
use super::crowd_route;
use super::crowd_traits;
use super::rng::GodotRng;

/// At most this much faster than usual over a wide street.
const MAX_HURRY: f64 = 1.6;
/// Turns sharper than this (rad) are walked as a curve, starting [`crowd_traits::Traits::cut`]
/// m before the corner (full cut from [`FULL_TURN`] rad on).
const MIN_TURN: f32 = 0.35;
const FULL_TURN: f32 = 1.2;
/// Pace while stepping to the waiting spot at a light.
const TO_SPOT: f64 = 0.8;

pub(super) fn norm(v: [f32; 2]) -> [f32; 2] {
    let l2 = v[0] * v[0] + v[1] * v[1];
    if l2 != 0.0 {
        let l = l2.sqrt();
        [v[0] / l, v[1] / l]
    } else {
        v
    }
}

pub(super) fn len(v: [f32; 2]) -> f32 {
    (v[0] * v[0] + v[1] * v[1]).sqrt()
}

pub(super) fn move_toward(from: f64, to: f64, delta: f64) -> f64 {
    if (to - from).abs() <= delta {
        to
    } else {
        from + (to - from).signum() * delta
    }
}

/// `lerp_angle` as in Godot (f64), result as f32 (node rotation).
pub(super) fn lerp_angle(from: f64, to: f64, w: f64) -> f32 {
    let tau = std::f64::consts::TAU;
    let diff = (to - from) % tau;
    let dist = (2.0 * diff) % tau - diff;
    (from + dist * w) as f32
}

/// What one person's step needs from the city.
pub(super) struct Ctx<'a> {
    pub(super) graph: &'a Graph,
    pub(super) cw: &'a mut Crosswalks,
    pub(super) lights: &'a PedLights,
    pub(super) rng: &'a mut GodotRng,
    /// Pull per node toward busy places ([`super::crowd_places`]).
    pub(super) pull: &'a [f32],
}

impl Walker {
    pub(super) fn choose_next(&mut self, c: &mut Ctx) {
        let next = self.next_on_route(c).unwrap_or_else(|| {
            c.graph
                .pick_next(self.current, self.previous, c.rng, c.pull)
        });
        self.target = next;
        self.pending = c.graph.crossing_between(self.current, next);
    }

    /// Next node on the way to the destination; plans a new one when arrived.
    fn next_on_route(&mut self, c: &mut Ctx) -> Option<i32> {
        if self.route.is_empty() {
            let goal = if self.goal >= 0 && self.goal != self.current {
                self.goal
            } else if self.goal == self.current {
                return None; // there: wait for the plan, look around meanwhile
            } else {
                crowd_route::pick_goal(c.graph, self.current, c.rng, c.pull)
            };
            let mut path = crowd_route::find(c.graph, self.current, goal)?;
            path.reverse();
            self.route = path;
        }
        let next = self.route.pop()?;
        if c.graph.neighbors[self.current as usize].contains(&next) {
            Some(next)
        } else {
            self.route.clear(); // knocked off the way: plan anew next time
            None
        }
    }

    pub(super) fn begin_leg(&mut self, c: &mut Ctx) -> State {
        self.choose_next(c);
        if self.pending >= 0 {
            State::Wait
        } else {
            State::Walk
        }
    }

    /// How far (m) before the target node the way already bends into the next leg.
    fn cut(&self, c: &Ctx) -> f64 {
        let Some(&next) = self.route.last() else {
            return 0.0;
        };
        if self.state != State::Walk || c.graph.crossing_between(self.target, next) >= 0 {
            return 0.0;
        }
        let (a, b) = (self.pos, c.graph.nodes[self.target as usize]);
        let n = c.graph.nodes[next as usize];
        let (u, v) = (
            norm([b[0] - a[0], b[1] - a[1]]),
            norm([n[0] - b[0], n[1] - b[1]]),
        );
        let turn = (u[0] * v[0] + u[1] * v[1]).clamp(-1.0, 1.0).acos();
        if turn < MIN_TURN {
            return 0.0;
        }
        let k = ((turn - MIN_TURN) / (FULL_TURN - MIN_TURN)).min(1.0);
        (crowd_traits::of(self.id).cut * k) as f64
    }

    fn step_toward(&mut self, delta: f64, c: &Ctx) -> bool {
        self.moving = true;
        let dest = self.aim.unwrap_or(c.graph.nodes[self.target as usize]);
        let dir = [dest[0] - self.pos[0], dest[1] - self.pos[1]];
        let dist = len(dir) as f64;
        if dist > ARRIVE_EPSILON {
            self.heading = norm(dir);
        }
        let travel = self.speed * self.soc.pace * self.hurry * delta;
        let early = self.cut(c);
        if dist <= travel.max(early) {
            if dist <= travel {
                self.pos = dest;
            } else {
                // Rounding the corner: carry on from here toward the next node.
                let n = norm(dir);
                let t = travel as f32;
                self.pos = [self.pos[0] + n[0] * t, self.pos[1] + n[1] * t];
            }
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

    pub(super) fn enter(&mut self, s: State, c: &mut Ctx) {
        match s {
            State::Walk => self.moving = true,
            State::Pause => {
                self.moving = false;
                self.pause_left = 1.0; // no longer entered: nobody stops for no reason
            }
            State::Wait => {
                self.moving = false;
                self.face_target(c);
                let offs: Vec<[f32; 2]> = (1..self.party)
                    .map(|s| crowd_groups::place(s, 0.0, self.dog.is_some()))
                    .collect();
                let (spot, row) =
                    c.cw.kerbs
                        .take(c.graph, self.current, self.target, self.id, &offs);
                self.kerb = self.current;
                self.wait_spot = spot;
                let patience = crowd_traits::of(self.id).patience;
                self.pause_left = crowd_kerb::delay(row, self.id, patience) as f64;
            }
            State::Cross => {
                self.moving = true;
                self.cw_id = self.pending;
                c.cw.occupants[self.pending as usize].insert(self.id);
                self.aim = Some(crowd_kerb::aim(
                    c.graph,
                    self.current,
                    self.target,
                    self.pos,
                ));
            }
        }
    }

    fn exit(&mut self, c: &mut Ctx) {
        if self.state == State::Cross && self.cw_id >= 0 {
            c.cw.occupants[self.cw_id as usize].remove(&self.id);
        }
        if self.state == State::Wait && self.kerb >= 0 {
            c.cw.kerbs.give_back(self.kerb, self.id);
            self.kerb = -1;
        }
        if self.state == State::Cross {
            self.aim = None;
        }
    }

    /// At a red light: step to the own waiting spot, face the street; on green let the
    /// rows ahead go first, then cross.
    fn wait(&mut self, delta: f64, c: &mut Ctx) {
        let to = self.wait_spot;
        let d = [to[0] - self.pos[0], to[1] - self.pos[1]];
        let dist = len(d) as f64;
        let step = self.speed * TO_SPOT * delta;
        if dist > step.max(0.02) {
            self.moving = true;
            self.heading = norm(d);
            let k = step as f32 / dist as f32;
            self.pos = [self.pos[0] + d[0] * k, self.pos[1] + d[1] * k];
        } else {
            self.pos = to;
            self.moving = false;
            self.face_target(c);
        }
        let needed = c.graph.edge_length(self.current, self.target) / self.speed;
        // A wide street takes longer than any green: start right at the fresh green
        // and hurry, instead of waiting at the kerb forever.
        let window = c.lights.start_window();
        let k = self.pending as usize;
        let claimed = c.cw.occupants[k].contains(&self.id);
        if !c.lights.can_start(c.cw, self.pending, needed.min(window)) {
            if claimed {
                c.cw.occupants[k].remove(&self.id); // the green is gone
            }
            return;
        }
        // Stepping off soon: cars already see someone at the crossing.
        c.cw.occupants[k].insert(self.id);
        self.pause_left -= delta;
        if self.pause_left <= 0.0 {
            self.hurry = (needed / window.max(1.0)).clamp(1.0, MAX_HURRY);
            self.transition(State::Cross, c);
        }
    }

    fn transition(&mut self, to: State, c: &mut Ctx) {
        self.exit(c);
        self.state = to;
        self.enter(to, c);
    }

    /// Gehirn-Schritt (`CitizenBrain.update`).
    pub(super) fn think(&mut self, delta: f64, c: &mut Ctx) {
        match self.state {
            State::Walk => {
                if !self.step_toward(delta, c) {
                    return;
                }
                self.arrive();
                let next = self.begin_leg(c);
                self.transition(next, c);
            }
            State::Pause => {
                self.pause_left -= delta;
                if self.pause_left <= 0.0 {
                    let next = self.begin_leg(c);
                    self.transition(next, c);
                }
            }
            State::Wait => self.wait(delta, c),
            State::Cross => {
                if !self.step_toward(delta, c) {
                    return;
                }
                c.cw.occupants[self.pending as usize].remove(&self.id);
                self.hurry = 1.0;
                self.arrive();
                let next = self.begin_leg(c);
                self.transition(next, c);
            }
        }
    }

    /// `Citizen._present` without body and dog.
    pub(super) fn present(&mut self, delta: f64, before: [f32; 2], sidewalk_y: f64) {
        self.moved = len([before[0] - self.pos[0], before[1] - self.pos[1]]);
        let ziel = if self.state == State::Cross {
            0.0
        } else {
            sidewalk_y
        };
        self.ground_y = move_toward(self.ground_y, ziel, LIFT_SPEED * delta);
        let to = libm::atan2(self.heading[0] as f64, self.heading[1] as f64);
        self.yaw = lerp_angle(self.yaw as f64, to, (TURN_SPEED * delta).min(1.0));
    }
}

#[cfg(test)]
mod tests {
    use super::super::crowd::Crowd;
    use super::*;
    use std::collections::{HashMap, HashSet};

    /// A street 22 m wide: too wide for the 12 s green at normal pace.
    #[test]
    fn wide_street_is_crossed_not_waited_at_forever() {
        let graph = Graph {
            nodes: vec![[0.0, 0.0], [22.0, 0.0]],
            neighbors: vec![vec![1], vec![0]],
            crossings: HashMap::from([((0, 1), 0)]),
            sidewalk_y: 0.15,
        };
        let mut crowd = Crowd::new(graph, GodotRng::new(7));
        crowd.cw = Crosswalks {
            intersection: vec![0],
            road_axis: vec![0],
            occupants: vec![HashSet::new()],
            ..Default::default()
        };
        crowd.lights = PedLights {
            flash: 4.0,
            times: vec![0.0],
            ..Default::default()
        };
        crowd.add(0, 1.3, 0);
        assert_eq!(crowd.walkers[0].state, State::Wait);
        let t = crowd.lights.timing;
        let cycle = 2.0 * (t.green + t.yellow + t.all_red);
        let dt = 0.05;
        let mut time = 0.0;
        while time < 2.0 * cycle && crowd.walkers[0].current != 1 {
            crowd.lights.times[0] = time % cycle;
            crowd.step(dt, &[]);
            time += dt;
        }
        assert_eq!(
            crowd.walkers[0].current, 1,
            "still at the kerb after two cycles"
        );
    }
}
