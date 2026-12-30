//! Where the asphalt is, for people leaving the sidewalk line (into a shop, to a bench, out
//! of a door, running off): straight ways over a roadway are not walked. Places are entered
//! from a sidewalk on their own side of the road ([`reachable`]); places without one are
//! left out.

use std::collections::HashMap;

use super::crowd::Graph;
use super::crowd_near::NodeGrid;
use super::crowd_places::Place;
use super::crowd_way::Walkway;

const CELL: f32 = 8.0;
/// Step (m) of the sampling along a way.
const SAMPLE: f32 = 0.5;
/// Metres of asphalt under a way that are still fine (a kerb's edge, a rounded corner).
const EDGE: f32 = 1.2;
/// Height difference (m) from which a road is another level.
const LEVEL: f32 = 2.5;
/// A place is entered from a sidewalk node at most this far (m) from it.
const ENTER: f32 = 25.0;

/// Pieces of roadway: from (xz), to (xz), half width, height.
#[derive(Default, Clone, Debug)]
pub struct Roads {
    segs: Vec<[f32; 6]>,
    cells: HashMap<(i32, i32), Vec<u32>>,
}

fn cell(p: [f32; 2]) -> (i32, i32) {
    ((p[0] / CELL).floor() as i32, (p[1] / CELL).floor() as i32)
}

impl Roads {
    /// Six numbers per piece, see [`Roads`].
    pub fn new(data: &[f32]) -> Self {
        let mut out = Self::default();
        for s in data.as_chunks::<6>().0 {
            let k = out.segs.len() as u32;
            out.segs.push(*s);
            let lo = cell([s[0].min(s[2]) - s[4], s[1].min(s[3]) - s[4]]);
            let hi = cell([s[0].max(s[2]) + s[4], s[1].max(s[3]) + s[4]]);
            for x in lo.0..=hi.0 {
                for z in lo.1..=hi.1 {
                    out.cells.entry((x, z)).or_default().push(k);
                }
            }
        }
        out
    }

    /// No streets known (old setups, tests).
    pub fn is_empty(&self) -> bool {
        self.segs.is_empty()
    }

    pub fn on(&self, p: [f32; 2], y: f32) -> bool {
        self.cells.get(&cell(p)).into_iter().flatten().any(|&k| {
            let s = self.segs[k as usize];
            (s[5] - y).abs() <= LEVEL
                && super::crowd_senses::to_segment(p, [s[0], s[1]], [s[2], s[3]]) < s[4]
        })
    }

    /// Whether the straight way from `a` to `b` at height `y` leads over a roadway.
    pub fn blocked(&self, a: [f32; 2], b: [f32; 2], y: f32) -> bool {
        if self.segs.is_empty() {
            return false;
        }
        let l = (b[0] - a[0]).hypot(b[1] - a[1]);
        let n = (l / SAMPLE).ceil().max(1.0) as usize;
        let hits = (0..=n)
            .filter(|&j| {
                let t = j as f32 / n as f32;
                self.on([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t], y)
            })
            .count();
        hits as f32 * l / (n + 1) as f32 > EDGE
    }
}

/// Gives every place the nearest sidewalk node from which it is reached without stepping
/// on a road; places without such a node are dropped.
pub fn reachable(list: Vec<Place>, graph: &Graph, way: &Walkway, roads: &Roads) -> Vec<Place> {
    if roads.segs.is_empty() {
        return list;
    }
    let grid = NodeGrid::new(&graph.nodes);
    list.into_iter()
        .filter_map(|mut p| {
            let mut near: Vec<(f32, usize)> = (grid.around(p.spot, ENTER).into_iter())
                .map(|k| (graph.nodes[k], k))
                .map(|(n, k)| ((n[0] - p.spot[0]).hypot(n[1] - p.spot[1]), k))
                .filter(|&(d, k)| d < ENTER && !graph.neighbors[k].is_empty())
                .collect();
            near.sort_by(|a, b| a.0.total_cmp(&b.0));
            let k = near.into_iter().map(|(_, k)| k).find(|&k| {
                let n = graph.nodes[k];
                let y = way.height_at(graph, n).unwrap_or(0.0);
                !roads.blocked(n, p.spot, y)
            })?;
            p.node = k as i32;
            Some(p)
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::super::crowd_places::{Kind, Places};
    use super::*;
    use crate::sim::crowd::{Crowd, State};
    use crate::sim::rng::GodotRng;

    /// Sidewalks at x = -6 and x = 6 along a road 8 m wide.
    fn street(both: bool) -> (Graph, Roads) {
        let mut nodes: Vec<[f32; 2]> = (0..5).map(|k| [-6.0, k as f32 * 12.0]).collect();
        let mut neighbors: Vec<Vec<i32>> = (0..5i32)
            .map(|k| {
                [k - 1, k + 1]
                    .into_iter()
                    .filter(|n| (0..5).contains(n))
                    .collect()
            })
            .collect();
        if both {
            nodes.extend((0..5).map(|k| [6.0, k as f32 * 12.0]));
            neighbors.extend((0..5i32).map(|k| {
                let near = [k - 1, k + 1].into_iter().filter(|n| (0..5).contains(n));
                near.map(|n| n + 5).collect()
            }));
        }
        let g = Graph {
            nodes,
            neighbors,
            ..Default::default()
        };
        (g, Roads::new(&[0.0, -20.0, 0.0, 70.0, 3.85, 0.0]))
    }

    fn shop(spot: [f32; 2], node: i32) -> Place {
        Place {
            kind: Kind::Shop,
            spot,
            face: [1.0, 0.0],
            users: 0,
            node,
            line: Vec::new(),
            hang: 0,
            queue: Vec::new(),
        }
    }

    #[test]
    fn places_are_entered_from_their_own_side() {
        let (g, roads) = street(true);
        let list = reachable(vec![shop([9.0, 24.0], 2)], &g, &Walkway::default(), &roads);
        assert_eq!(list[0].node, 7);
        let (g, roads) = street(false);
        let list = reachable(vec![shop([9.0, 24.0], 2)], &g, &Walkway::default(), &roads);
        assert!(list.is_empty(), "no sidewalk on that side");
    }

    #[test]
    fn another_level_does_not_block() {
        let (_, roads) = street(true);
        assert!(roads.blocked([-6.0, 0.0], [6.0, 0.0], 0.0));
        assert!(!roads.blocked([-6.0, 0.0], [6.0, 0.0], 6.0));
    }

    /// People shopping on both sides never walk over the road to a shop.
    #[test]
    fn nobody_crosses_the_road_to_a_shop() {
        let (g, roads) = street(true);
        let shops = vec![shop([9.0, 24.0], 7), shop([-9.0, 30.0], 2)];
        let mut c = Crowd::new(g, GodotRng::new(3));
        c.places = Places::new(shops, &c.graph, 14.0);
        c.places.roads = roads;
        for id in 0..12 {
            c.add(id, 1.3, (id % 10) as i32);
        }
        let mut visits = 0;
        for _ in 0..60 * 120 {
            c.step(1.0 / 60.0, &[]);
            for w in &c.walkers {
                visits += w.visit.is_some() as i32;
                assert!(w.pos[0].abs() > 3.8, "{:?} on the road", w.pos);
            }
        }
        assert!(visits > 0, "somebody went shopping");
    }

    /// However many are inside already: everybody goes to the door, not beside it.
    #[test]
    fn a_full_building_keeps_its_door() {
        let (g, roads) = street(true);
        let mut home = shop([9.0, 24.0], 7);
        home.kind = Kind::Building;
        let mut c = Crowd::new(g, GodotRng::new(3));
        c.places = Places::new(vec![home], &c.graph, 14.0);
        c.places.roads = roads;
        for id in 0..40 {
            c.add(id, 1.3, 7);
            assert!(crate::sim::crowd_visits::book(&mut c, id as usize, 0, true));
            let v = c.walkers[id as usize].visit.as_ref().unwrap();
            assert_eq!(v.spot, [9.0, 24.0]);
        }
    }

    /// On a crossing people only step down where the asphalt begins; so do companions.
    #[test]
    fn crossing_people_step_down_at_the_kerb_only() {
        let (mut g, roads) = street(true);
        g.sidewalk_y = 0.15;
        let mut c = Crowd::new(g, GodotRng::new(3));
        c.places.roads = roads;
        c.add(0, 1.3, 2);
        c.add(1, 1.3, 2);
        c.walkers[1].follow = Some((0, [0.0, 0.0]));
        for (x, want) in [(-5.0, 0.15), (0.0, 0.0), (5.0, 0.15)] {
            for _ in 0..30 {
                c.walkers[0].state = State::Cross;
                c.walkers[0].pos = [x, 24.0];
                c.advance(1, 1.0 / 60.0);
                let (s, y) = (c.walkers[0].pos, c.graph.sidewalk_y);
                let on = c.places.roads.on(s, 0.0);
                c.walkers[0].present(1.0 / 60.0, s, y, if on { 0.0 } else { y });
            }
            assert!((c.walkers[0].ground_y - want).abs() < 1e-3, "{x}");
            assert!((c.walkers[1].ground_y - want).abs() < 1e-3, "{x}");
        }
    }
}
