//! One person's step ([`Crowd::advance`]): companions follow their leader, whoever stands
//! aside, visits a place or rides along does that, everybody else walks their way.

use super::crowd::Crowd;
use super::crowd_crowding::draw;
use super::crowd_dogs::Dog;
use super::crowd_person::State;
use super::crowd_visits;
use super::crowd_walker::Ctx;
use super::crowd_way::ground;

impl Crowd {
    /// Person `i` follows `leader` with offset `off` (`Citizen.follow` + `advance(0)`).
    pub fn follow(&mut self, i: usize, leader: usize, off: [f32; 2]) {
        crowd_visits::cancel(self, i);
        self.free_kerb(i);
        if self.walkers[i].follow.is_none() {
            self.walkers[leader].party = self.walkers[leader].party.saturating_add(1);
        }
        self.walkers[i].follow = Some((leader, off));
        self.walkers[i].speed = self.walkers[leader].speed;
        // The step below puts them next to the leader; without this they would sink or rise there
        // from the height of the place they were at before.
        self.walkers[i].ground_y = self.walkers[leader].ground_y;
        if self.walkers[i].dog.is_some() {
            self.walkers[i].dog = Some(Dog::new());
        }
        self.advance(i, 0.0);
    }

    /// `Citizen.advance` for person `i`.
    pub fn advance(&mut self, i: usize, delta: f64) {
        let sidewalk_y = self.graph.sidewalk_y;
        if self.walkers[i].mood.rides() {
            self.walkers[i].moved = 0.0; // carried along by the car ([`super::wishes`])
            return;
        }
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
            if self.places.roads.is_empty() {
                w.ground_y = l.ground_y;
                w.present(delta, before, sidewalk_y, 0.0);
                return;
            }
            // Companions stand on their own ground: at a kerb the leader may be on the road.
            let base = ground(&self.way, &self.graph, w.pos);
            let kerb = l.state == State::Cross && self.places.roads.on(w.pos, base as f32);
            w.present(delta, before, if kerb { 0.0 } else { sidewalk_y }, base);
            return;
        }
        if self.walkers[i].stop.is_some() {
            let w = &mut self.walkers[i];
            let before = w.pos;
            super::crowd_chat::walk(w, delta, &self.graph);
            let base = ground(&self.way, &self.graph, w.pos);
            w.present(delta, before, sidewalk_y, base);
            return;
        }
        if self.walkers[i].visit.is_some() {
            let w = &mut self.walkers[i];
            let before = w.pos;
            crowd_visits::walk(w, delta, &mut self.places, &self.graph);
            let base = ground(&self.way, &self.graph, w.pos);
            w.present(delta, before, sidewalk_y, base);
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
        let mut base = ground(&self.way, &self.graph, w.pos);
        // A crossing starts and ends on the sidewalk: only the asphalt lies lower.
        let roads = &self.places.roads;
        if w.state == State::Cross && !roads.is_empty() && !roads.on(w.pos, base as f32) {
            base += sidewalk_y;
        }
        w.present(delta, before, sidewalk_y, base);
    }

    /// One of `nodes` for someone to appear at ([`Crowding::pick`]); -1 if empty.
    pub fn pick_busy(&mut self, nodes: &[i32]) -> i32 {
        let (graph, pull) = (&self.graph, &self.places.pull);
        let venues = super::crowd_venue::appear_weights(&self.places, graph.nodes.len());
        self.crowding
            .pick(nodes, graph, (pull, &venues), &mut self.rng)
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
