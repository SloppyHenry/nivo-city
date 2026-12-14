//! One person's walk: route choice, crossing at lights, turning and ground lift.

use super::crowd::*;
use super::crowd_route;
use super::rng::GodotRng;

/// At most this much faster than usual over a wide street.
const MAX_HURRY: f64 = 1.6;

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

    fn step_toward(&mut self, delta: f64, c: &Ctx) -> bool {
        self.moving = true;
        let dest = c.graph.nodes[self.target as usize];
        let dir = [dest[0] - self.pos[0], dest[1] - self.pos[1]];
        let dist = len(dir) as f64;
        if dist > ARRIVE_EPSILON {
            self.heading = norm(dir);
        }
        let travel = self.speed * self.soc.pace * self.hurry * delta;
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

    pub(super) fn enter(&mut self, s: State, c: &mut Ctx) {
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
    pub(super) fn think(&mut self, delta: f64, c: &mut Ctx) {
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
                // A wide street takes longer than any green: start right at the fresh green
                // and hurry, instead of waiting at the kerb forever.
                let window = c.lights.start_window();
                if c.lights.can_start(c.cw, self.pending, needed.min(window)) {
                    self.hurry = (needed / window.max(1.0)).clamp(1.0, MAX_HURRY);
                    self.transition(State::Cross, c);
                }
            }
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
