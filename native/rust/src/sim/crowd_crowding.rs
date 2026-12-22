//! Keeps people from piling up: how many stand in each patch of sidewalk is counted now
//! and then, and the draw of a busy spot shrinks the more people are already there.
//! Without this, everyone who reappears near the player or picks a destination heads
//! for the same few hot spots (at night often a single one), and a crowd forms on an
//! otherwise empty street.

use std::collections::HashMap;

use super::crowd::{Graph, Walker};
use super::crowd_places::Places;
use super::rng::GodotRng;

/// Size of a counted patch (m).
const CELL: f32 = 12.0;
/// From about this many people in a patch on, it draws noticeably less.
const SOFT: f32 = 4.0;
/// Weight of a spot with nothing around it when people appear.
const SPOT_BASE: f32 = 0.05;

#[derive(Default)]
pub struct Crowding {
    /// People per patch at the last count.
    occ: HashMap<(i32, i32), u16>,
    /// Pull per node damped by the people already there: what draws people now.
    pub draw: Vec<f32>,
}

fn cell(p: [f32; 2]) -> (i32, i32) {
    ((p[0] / CELL).floor() as i32, (p[1] / CELL).floor() as i32)
}

/// How much `n` people in a patch damp its draw (1 = not at all).
fn damp(n: u16) -> f32 {
    let r = n as f32 / SOFT;
    1.0 / (1.0 + r * r)
}

impl Crowding {
    /// Counts the people anew and recomputes the draw of every node.
    pub fn refresh(&mut self, walkers: &[Walker], graph: &Graph, pull: &[f32]) {
        self.occ.clear();
        for w in walkers.iter().filter(|w| !w.parked) {
            *self.occ.entry(cell(w.pos)).or_default() += 1;
        }
        let occ = &self.occ;
        self.draw = graph
            .nodes
            .iter()
            .enumerate()
            .map(|(i, &n)| {
                let p = pull.get(i).copied().unwrap_or(0.0).max(0.0);
                p * damp(occ.get(&cell(n)).copied().unwrap_or(0))
            })
            .collect();
    }

    /// One of `nodes` for someone to appear at: busy ones (buildings, places) more likely,
    /// crowded ones less. The pick counts at once, so a batch of people spreads out.
    /// `draw`: pull and extra weight per node.
    pub fn pick(
        &mut self,
        nodes: &[i32],
        graph: &Graph,
        (pull, extra): (&[f32], &[f32]),
        rng: &mut GodotRng,
    ) -> i32 {
        let Some(&last) = nodes.last() else {
            return -1;
        };
        let at = |n: i32| graph.nodes.get(n as usize).map_or((0, 0), |&p| cell(p));
        let weight = |n: i32, occ: &HashMap<(i32, i32), u16>| {
            let p = pull.get(n as usize).copied().unwrap_or(0.0).max(0.0);
            let more = extra.get(n as usize).copied().unwrap_or(0.0);
            (SPOT_BASE + p.sqrt() + more) * damp(occ.get(&at(n)).copied().unwrap_or(0))
        };
        let total: f32 = nodes.iter().map(|&n| weight(n, &self.occ)).sum();
        let mut pick = rng.randf() as f32 * total;
        let mut out = last;
        for &n in nodes {
            pick -= weight(n, &self.occ);
            if pick <= 0.0 {
                out = n;
                break;
            }
        }
        *self.occ.entry(at(out)).or_default() += 1;
        out
    }
}

/// How much the crowd at `p` damps the draw of a place there (1 = nobody around).
pub fn damp_at(c: &Crowding, p: [f32; 2]) -> f32 {
    damp(c.occ.get(&cell(p)).copied().unwrap_or(0))
}

/// What draws people to each node now: pull damped by crowding, until counted plain pull.
pub fn draw<'a>(crowding: &'a Crowding, places: &'a Places, graph: &Graph) -> &'a [f32] {
    if crowding.draw.len() == graph.nodes.len() {
        &crowding.draw
    } else {
        &places.pull
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_batch_spreads_over_the_busy_spots() {
        // Node 0 draws far more than the others, all lie in different patches.
        let graph = Graph {
            nodes: (0..10).map(|i| [i as f32 * 30.0, 0.0]).collect(),
            neighbors: vec![Vec::new(); 10],
            ..Default::default()
        };
        let mut pull = vec![0.3; 10];
        pull[0] = 6.0;
        let mut c = Crowding::default();
        let mut rng = GodotRng::new(3);
        let nodes: Vec<i32> = (0..10).collect();
        let mut at_hot = 0;
        for _ in 0..40 {
            at_hot += (c.pick(&nodes, &graph, (&pull, &[]), &mut rng) == 0) as usize;
        }
        // Without damping almost all 40 would land on node 0.
        assert!(at_hot <= 12, "{at_hot} of 40 at the hot spot");
        assert!(at_hot >= 3, "the busy spot still draws most: {at_hot}");
    }

    #[test]
    fn crowded_nodes_draw_less() {
        let graph = Graph {
            nodes: vec![[0.0, 0.0], [100.0, 0.0]],
            neighbors: vec![Vec::new(); 2],
            ..Default::default()
        };
        assert!(damp(12) < 0.2 && damp(0) == 1.0);
        let mut c = Crowding::default();
        c.refresh(&[], &graph, &[2.0, 2.0]);
        assert_eq!(c.draw, vec![2.0, 2.0]);
    }
}
