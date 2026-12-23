//! How many people belong around the player: a budget from what stands there and the
//! time of day (the pull of buildings and places), as games do with population density
//! per area and hour. People beyond the budget are parked: invisible, not simulated and
//! not in anybody's way, until they are needed again somewhere out of sight
//! (`CitizenRecycler` decides where, since only it knows the camera).

use super::crowd::{Crowd, State};
use super::crowd_visits;

/// People per sidewalk node with nothing around it (a bare stretch of road), and per unit
/// of pull on a node. Calibrated on the city map with all 320 people (most density):
/// within 140 m about 140 by day in the busiest centre, 15 to 60 at night
/// (tools/dev/messung/crowd_budget.gd).
const BUDGET_BASE: f32 = 0.016;
const PEOPLE_PER_PULL: f32 = 0.08;
/// Never more than this many, however many places there are: the frame rate.
const MOST: f32 = 150.0;
/// Someone inside who comes out within this many seconds counts as out and about.
const OUT_SOON: f32 = 5.0;

impl Crowd {
    /// People wanted within `radius` of `at` right now (with all 320 people; the caller
    /// scales it to the people there are).
    pub fn budget(&self, at: [f32; 2], radius: f32) -> usize {
        let r2 = radius * radius;
        let pull = &self.places.pull;
        let sum: f32 = self
            .graph
            .nodes
            .iter()
            .enumerate()
            .filter(|(_, n)| (n[0] - at[0]).powi(2) + (n[1] - at[1]).powi(2) <= r2)
            .map(|(i, _)| BUDGET_BASE + PEOPLE_PER_PULL * pull.get(i).copied().unwrap_or(0.0))
            .sum();
        let guests = super::crowd_venue::budget(&self.places, at, radius);
        (sum + guests).min(MOST).round() as usize
    }

    /// People (companions included) out and about within `radius` of `at`. Who stays in
    /// a building for a while (at home, at work, at the end of an errand) is not out and
    /// about; who is about to step out of a door is.
    pub fn active_near(&self, at: [f32; 2], radius: f32) -> usize {
        let r2 = radius * radius;
        (0..self.walkers.len())
            .filter(|&i| !self.walkers[i].parked && !crowd_visits::indoors(self, i, OUT_SOON))
            .filter(|&i| {
                let w = &self.walkers[i];
                (w.pos[0] - at[0]).powi(2) + (w.pos[1] - at[1]).powi(2) <= r2
            })
            .count()
    }

    /// Parks person `i` with their companions; false for companions, residents (they
    /// live their day) and people on a crossing.
    pub fn park(&mut self, i: usize) -> bool {
        let Some(w) = self.walkers.get(i) else {
            return false;
        };
        let held = w.parked || w.follow.is_some() || w.resident.is_some() || !w.mood.free();
        if held || w.state == State::Cross {
            return false;
        }
        crowd_visits::cancel(self, i);
        self.free_kerb(i);
        self.walkers[i].trip = None;
        super::crowd_chat::cancel(self, i);
        self.set_parked(i, true);
        true
    }

    /// Puts person `i` at node `start` and out and about again ([`Crowd::relocate`]).
    pub fn bring(&mut self, i: usize, start: i32) -> bool {
        if !self.relocate(i, start) {
            return false;
        }
        // Out of sight near `start`: step out of a door there (or stand at a stop).
        super::crowd_trip::emerge(self, i, start);
        self.set_parked(i, false);
        true
    }

    pub(super) fn set_parked(&mut self, i: usize, on: bool) {
        for j in 0..self.walkers.len() {
            if j == i || self.walkers[j].follow.is_some_and(|(l, _)| l == i) {
                self.walkers[j].parked = on;
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::super::crowd::{Crowd, Graph};
    use super::super::rng::GodotRng;
    use super::MOST;

    fn street() -> Crowd {
        let graph = Graph {
            nodes: (0..20).map(|i| [i as f32 * 5.0, 0.0]).collect(),
            neighbors: (0..20)
                .map(|i: i32| {
                    [i - 1, i + 1]
                        .into_iter()
                        .filter(|n| (0..20).contains(n))
                        .collect()
                })
                .collect(),
            ..Default::default()
        };
        Crowd::new(graph, GodotRng::new(2))
    }

    #[test]
    fn busy_streets_want_more_people() {
        let mut c = street();
        let bare = c.budget([50.0, 0.0], 200.0);
        c.places.pull = vec![20.0; 20];
        assert!(c.budget([50.0, 0.0], 200.0) > bare);
        c.places.pull = vec![2000.0; 20];
        assert_eq!(c.budget([50.0, 0.0], 200.0), MOST as usize);
    }

    #[test]
    fn parked_people_are_left_out_and_come_back() {
        let mut c = street();
        c.add(0, 1.3, 3);
        c.add(1, 1.3, 9);
        c.follow(1, 0, [0.5, 0.0]);
        assert_eq!(c.active_near([20.0, 0.0], 500.0), 2);
        assert!(!c.park(1), "companions go with their leader");
        assert!(c.park(0));
        assert_eq!(c.active_near([20.0, 0.0], 500.0), 0);
        let pos = c.walkers[0].pos;
        c.step(0.5, &[]);
        assert_eq!(c.walkers[0].pos, pos, "parked people do not walk");
        assert!(c.bring(0, 15));
        assert_eq!(c.active_near([75.0, 0.0], 1.0), 1);
        assert!(!c.walkers[1].parked);
    }
}
