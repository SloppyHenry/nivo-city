//! Routenwahl wie `LaneRouter` (src/world/traffic/lanes/lane_router.gd): feste Ziel-Spuren,
//! an jeder Gabelung das Stück mit dem kürzesten Restweg (Dijkstra rückwärts, je Ziel
//! einmal gerechnet), mit Anteil [`WANDER`] zufällig.

use std::collections::HashMap;
use std::sync::{Arc, RwLock};

use super::heap::MinHeap;
use super::lanes::LaneNet;
use super::rng::GodotRng;

pub const GOALS: usize = 48;
pub const WANDER: f64 = 0.15;

/// Was die Routenwahl je Auto braucht (Ziel und eigener Zufall).
pub struct RouteState<'a> {
    pub goal: &'a mut i32,
    pub rng: &'a mut GodotRng,
}

pub struct LaneRouter {
    pub net: Arc<LaneNet>,
    pub goals: Vec<i32>,
    lanes: Vec<i32>,
    prev: Vec<Vec<i32>>,
    /// Restwege je Ziel; geteilt über Threads, einmal gerechnet.
    dist: RwLock<HashMap<i32, Arc<Vec<f32>>>>,
}

impl LaneRouter {
    /// Wie `LaneRouter.create`: würfelt [`GOALS`] Ziel-Spuren mit `rng`.
    pub fn new(net: Arc<LaneNet>, rng: &mut GodotRng) -> Self {
        let lanes = net.lane_indices();
        let mut prev = vec![Vec::new(); net.pieces.len()];
        for (i, p) in net.pieces.iter().enumerate() {
            for &o in &p.next {
                prev[o as usize].push(i as i32);
            }
        }
        let mut goals = Vec::new();
        if !lanes.is_empty() {
            for _ in 0..GOALS {
                goals.push(lanes[rng.randi_range(0, lanes.len() as i32 - 1) as usize]);
            }
        }
        Self {
            net,
            goals,
            lanes,
            prev,
            dist: RwLock::new(HashMap::new()),
        }
    }

    /// Router mit vorgegebenen Zielen (aus GDScript übernommen).
    pub fn with_goals(net: Arc<LaneNet>, goals: Vec<i32>) -> Self {
        let mut r = Self::new(net, &mut GodotRng::new(0));
        r.goals = goals;
        r
    }

    /// Zufällige Spur (Start, Notsprung); -1 ohne Spuren.
    pub fn random_lane(&self, rng: &mut GodotRng) -> i32 {
        if self.lanes.is_empty() {
            return -1;
        }
        self.lanes[rng.randi_range(0, self.lanes.len() as i32 - 1) as usize]
    }

    /// Nächstes Stück nach `p`; -1 ohne Nachfolger (`LaneRouter.choose`).
    pub fn choose(&self, st: RouteState, p: i32) -> i32 {
        let options = &self.net.pieces[p as usize].next;
        if options.is_empty() {
            return -1;
        }
        if options.len() == 1 {
            return options[0];
        }
        if *st.goal < 0 || *st.goal == p {
            *st.goal = self.goals[st.rng.randi_range(0, self.goals.len() as i32 - 1) as usize];
        }
        if st.rng.randf() < WANDER {
            return options[st.rng.randi_range(0, options.len() as i32 - 1) as usize];
        }
        let dist = self.distances(*st.goal);
        let mut best = options[0];
        for &o in options {
            if dist[o as usize] < dist[best as usize] {
                best = o;
            }
        }
        if dist[best as usize].is_infinite() {
            *st.goal = -1;
            return options[st.rng.randi_range(0, options.len() as i32 - 1) as usize];
        }
        best
    }

    /// Restweg je Stück bis zum Anfang von `goal` (INF = unerreichbar).
    pub fn distances(&self, goal: i32) -> Arc<Vec<f32>> {
        if let Some(d) = self.dist.read().unwrap().get(&goal) {
            return d.clone();
        }
        let n = self.net.pieces.len();
        let mut dist = vec![f32::INFINITY; n];
        dist[goal as usize] = 0.0;
        let mut heap = MinHeap::default();
        heap.push(0.0, goal);
        while !heap.is_empty() {
            let (d, p) = heap.pop();
            if d > dist[p as usize] {
                continue;
            }
            for &q in &self.prev[p as usize] {
                let nd = d as f64 + self.net.pieces[q as usize].length as f64;
                if nd < dist[q as usize] as f64 {
                    dist[q as usize] = nd as f32;
                    heap.push(nd, q);
                }
            }
        }
        let dist = Arc::new(dist);
        self.dist.write().unwrap().insert(goal, dist.clone());
        dist
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::sim::lanes::{Kind, Piece};

    /// Ring aus drei Spuren 0 -> 1 -> 2 -> 0, dazu Abkürzung 0 -> 2.
    fn ring() -> Arc<LaneNet> {
        let mk = |len: f32| Piece::new(Kind::Lane, vec![[0.0; 3], [0.0, 0.0, len]], 8.3);
        let mut pieces = vec![mk(10.0), mk(20.0), mk(5.0)];
        pieces[0].next = vec![1, 2];
        pieces[1].next = vec![2];
        pieces[2].next = vec![0];
        Arc::new(LaneNet { pieces })
    }

    #[test]
    fn distances_run_backwards() {
        let r = LaneRouter::with_goals(ring(), vec![2]);
        let d = r.distances(2);
        assert_eq!(d.as_slice(), &[10.0, 20.0, 0.0]);
    }

    #[test]
    fn choose_takes_shortest_unless_wandering() {
        let r = LaneRouter::with_goals(ring(), vec![2]);
        let mut rng = GodotRng::new(3);
        let mut picks = [0; 3];
        for _ in 0..200 {
            let mut goal = 2;
            picks[r.choose(
                RouteState {
                    goal: &mut goal,
                    rng: &mut rng,
                },
                0,
            ) as usize] += 1;
        }
        assert!(picks[2] > picks[1] * 4, "{picks:?}");
    }
}
