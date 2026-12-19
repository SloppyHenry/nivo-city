//! The sidewalk graph people walk on, the crossings and the pedestrian lights.

use std::collections::{HashMap, HashSet};

use super::lights::{Light, Timing, vehicle_light};
use super::rng::GodotRng;

/// How strongly people turn toward pull (busy places) at a junction.
const PULL_LEAN: f32 = 1.0;

/// Gehweg-Graph (`SidewalkGraph`).
#[derive(Default)]
pub struct Graph {
    pub nodes: Vec<[f32; 2]>,
    pub neighbors: Vec<Vec<i32>>,
    pub crossings: HashMap<(i32, i32), i32>,
    pub sidewalk_y: f64,
}

impl Graph {
    pub(super) fn crossing_between(&self, a: i32, b: i32) -> i32 {
        *self.crossings.get(&(a.min(b), a.max(b))).unwrap_or(&-1)
    }

    pub(super) fn edge_length(&self, a: i32, b: i32) -> f64 {
        let (p, q) = (self.nodes[a as usize], self.nodes[b as usize]);
        let (x, y) = (p[0] - q[0], p[1] - q[1]);
        (x * x + y * y).sqrt() as f64
    }

    /// Next node: random, leaning toward nodes with more pull (busy places).
    pub(super) fn pick_next(
        &self,
        current: i32,
        previous: i32,
        rng: &mut GodotRng,
        pull: &[f32],
    ) -> i32 {
        let nb = &self.neighbors[current as usize];
        let options: Vec<i32> = nb.iter().copied().filter(|&n| n != previous).collect();
        if options.is_empty() {
            return if nb.is_empty() { current } else { previous };
        }
        let weight = |n: i32| 1.0 + PULL_LEAN * pull.get(n as usize).copied().unwrap_or(0.0);
        let total: f32 = options.iter().map(|&n| weight(n)).sum();
        let mut pick = rng.randf() as f32 * total;
        for &n in &options {
            pick -= weight(n);
            if pick <= 0.0 {
                return n;
            }
        }
        options[options.len() - 1]
    }
}

/// Crossings: junction and axis of the street being crossed, plus who is on it.
#[derive(Default)]
pub struct Crosswalks {
    pub intersection: Vec<i32>,
    pub road_axis: Vec<i32>,
    pub occupants: Vec<HashSet<i64>>,
    /// Waiting spots taken at the kerbs ([`super::crowd_kerb`]).
    pub kerbs: super::crowd_kerb::Kerbs,
}

/// Pedestrian lights like `TrafficPhaseModel.can_pedestrian_start`.
#[derive(Default)]
pub struct PedLights {
    pub timing: Timing,
    pub flash: f64,
    pub times: Vec<f64>,
}

impl PedLights {
    pub(super) fn walk_remaining(&self, time: f64, road_axis: i32) -> f64 {
        let green_axis = if road_axis == 0 { 1 } else { 0 };
        if vehicle_light(&self.timing, time, green_axis) != Light::Green {
            return 0.0;
        }
        let half = self.timing.green + self.timing.yellow + self.timing.all_red;
        let t = if time < half { time } else { time - half };
        self.timing.green - t
    }

    /// Longest walk time a crossing can demand: the green before it starts to blink.
    pub(super) fn start_window(&self) -> f64 {
        (self.timing.green - self.flash - 0.5).max(1.0)
    }

    pub(super) fn can_start(&self, cw: &Crosswalks, k: i32, needed: f64) -> bool {
        let k = k as usize;
        let Some(&time) = self.times.get(cw.intersection[k] as usize) else {
            return false;
        };
        let rest = self.walk_remaining(time, cw.road_axis[k]);
        // walk_state == WALK: time left above the blink time.
        rest > 0.0 && rest > self.flash && rest >= needed
    }
}
