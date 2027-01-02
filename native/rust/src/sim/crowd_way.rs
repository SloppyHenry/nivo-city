//! The sidewalk as an area, not only a line: per graph node the height of the street
//! surface there and the free half width of the sidewalk. People keep inside that band
//! (steering, standing, stumbling, running off), stand on the ground on slopes, and
//! whoever is outside it (crossing, thrown, dodging onto the road) is on the roadway for
//! the cars ([`Walkway::off_by`]).
//!
//! Without data (old setups, tests) nothing changes: flat ground, the fixed sideways
//! room of [`super::crowd_social::MAX_SIDE`], nobody is held back.

use std::collections::HashMap;

use super::crowd::{Crowd, Graph, State};
use super::crowd_social::{MAX_SIDE, dot, sub};

/// Cell size (m) of the search grid; links are at most about 12 m long.
const CELL: f32 = 8.0;
/// Half a body (m): the sideways shift keeps the shoulders on the sidewalk.
pub const BODY_HALF: f32 = 0.3;
/// Further than this (m) off the sidewalk band a person counts as on the roadway.
const ROAD_FROM: f32 = 0.3;
/// Houses are looked for every so many metres along a link and this far beside it (m).
const SAMPLE: f32 = 0.5;
const LOOK_ASIDE: f32 = 3.0;

/// One link of the graph: its two nodes and whether it crosses the road.
#[derive(Clone, Copy)]
struct Seg {
    a: u32,
    b: u32,
    crossing: bool,
    /// Half width (m) houses beside it leave ([`Walkway::squeeze`]).
    free: f32,
}

/// Nearest link to a point: index, share along it (0..1), distance.
#[derive(Clone, Copy)]
struct Near {
    seg: usize,
    t: f32,
    dist: f32,
}

#[derive(Default)]
pub struct Walkway {
    /// Height (m) of the street surface per node; empty = flat.
    heights: Vec<f32>,
    /// Free half width (m) of the sidewalk per node; empty = no band known.
    room: Vec<f32>,
    segs: Vec<Seg>,
    cells: HashMap<(i32, i32), Vec<u32>>,
    /// Whether the houses beside the links are known.
    pub squeezed: bool,
}

fn cell(p: [f32; 2]) -> (i32, i32) {
    ((p[0] / CELL).floor() as i32, (p[1] / CELL).floor() as i32)
}

impl Walkway {
    /// Band of `graph` with `heights` and `room` per node (either may be empty).
    pub fn new(graph: &Graph, heights: Vec<f32>, room: Vec<f32>) -> Self {
        let n = graph.nodes.len();
        let heights = if heights.len() == n {
            heights
        } else {
            Vec::new()
        };
        let room = if room.len() == n { room } else { Vec::new() };
        let mut w = Self {
            heights,
            room,
            ..Default::default()
        };
        for (a, nb) in graph.neighbors.iter().enumerate() {
            for &b in nb {
                if (b as usize) <= a || b as usize >= n {
                    continue;
                }
                let crossing = graph.crossing_between(a as i32, b) >= 0;
                w.insert(graph, a as u32, b as u32, crossing);
            }
        }
        w
    }

    fn insert(&mut self, graph: &Graph, a: u32, b: u32, crossing: bool) {
        let k = self.segs.len() as u32;
        self.segs.push(Seg {
            a,
            b,
            crossing,
            free: f32::INFINITY,
        });
        let (p, q) = (graph.nodes[a as usize], graph.nodes[b as usize]);
        let grow = self.room_of(a).max(self.room_of(b)) + 1.0;
        let lo = cell([p[0].min(q[0]) - grow, p[1].min(q[1]) - grow]);
        let hi = cell([p[0].max(q[0]) + grow, p[1].max(q[1]) + grow]);
        for cx in lo.0..=hi.0 {
            for cz in lo.1..=hi.1 {
                self.cells.entry((cx, cz)).or_default().push(k);
            }
        }
    }

    /// Narrows the band where a house stands closer to the walking line, so nobody who steps
    /// aside ends up in its wall. Lines that lead through a house (a passage) stay.
    pub fn squeeze(&mut self, graph: &Graph, walls: &super::walls::Walls) {
        self.squeezed = true;
        for s in self.segs.iter_mut().filter(|s| !s.crossing) {
            let (a, b) = (graph.nodes[s.a as usize], graph.nodes[s.b as usize]);
            let d = sub(b, a);
            let n = (dot(d, d).sqrt() / SAMPLE).ceil().max(1.0) as usize;
            for k in 0..=n {
                let t = k as f32 / n as f32;
                let p = [a[0] + d[0] * t, a[1] + d[1] * t];
                match walls.nearest(p, LOOK_ASIDE) {
                    Some((_, far)) if far > 0.0 => s.free = s.free.min((far - BODY_HALF).max(0.0)),
                    _ => {}
                }
            }
        }
    }

    /// Whether the band is known (otherwise everything stays as without it).
    pub fn active(&self) -> bool {
        !self.room.is_empty()
    }

    fn room_of(&self, n: u32) -> f32 {
        self.room
            .get(n as usize)
            .copied()
            .unwrap_or(MAX_SIDE + BODY_HALF)
    }

    /// Sideways room (m) for a walking body between nodes `a` and `b` (either side of
    /// the line), at most [`MAX_SIDE`].
    pub fn side_room(&self, a: i32, b: i32) -> f32 {
        if !self.active() || a < 0 || b < 0 {
            return MAX_SIDE;
        }
        let r = self.room_of(a as u32).min(self.room_of(b as u32)) - BODY_HALF;
        r.clamp(0.1, MAX_SIDE)
    }

    /// Nearest link to `p` (crossings only if `crossings`) within the searched cells.
    fn nearest(&self, graph: &Graph, p: [f32; 2], crossings: bool) -> Option<Near> {
        let (cx, cz) = cell(p);
        let mut best: Option<Near> = None;
        for dx in -1..=1 {
            for dz in -1..=1 {
                for &k in self.cells.get(&(cx + dx, cz + dz)).into_iter().flatten() {
                    let s = self.segs[k as usize];
                    if s.crossing && !crossings {
                        continue;
                    }
                    let (a, b) = (graph.nodes[s.a as usize], graph.nodes[s.b as usize]);
                    let ab = sub(b, a);
                    let l2 = dot(ab, ab).max(1e-6);
                    let t = (dot(sub(p, a), ab) / l2).clamp(0.0, 1.0);
                    let d = sub(p, [a[0] + ab[0] * t, a[1] + ab[1] * t]);
                    let dist = dot(d, d).sqrt();
                    if best.is_none_or(|b| dist < b.dist) {
                        best = Some(Near {
                            seg: k as usize,
                            t,
                            dist,
                        });
                    }
                }
            }
        }
        best
    }

    /// Height (m) of the street surface under `p`, from the nearest link; `None` if flat
    /// or far from any link.
    pub fn height_at(&self, graph: &Graph, p: [f32; 2]) -> Option<f32> {
        if self.heights.is_empty() {
            return None;
        }
        let n = self.nearest(graph, p, true)?;
        let s = self.segs[n.seg];
        let (ha, hb) = (self.heights[s.a as usize], self.heights[s.b as usize]);
        Some(ha + (hb - ha) * n.t)
    }

    /// Whether the streets leave height 0 anywhere.
    pub fn hilly(&self) -> bool {
        self.heights.iter().any(|h| *h != 0.0)
    }

    /// Half width of the band at the nearest point of link `n`.
    fn band(&self, n: Near) -> f32 {
        let s = self.segs[n.seg];
        let (ra, rb) = (self.room_of(s.a), self.room_of(s.b));
        (ra + (rb - ra) * n.t).min(s.free)
    }

    /// How far (m) `p` lies outside the sidewalk band (0 on it or where none is near).
    pub fn off_by(&self, graph: &Graph, p: [f32; 2]) -> f32 {
        if !self.active() {
            return 0.0;
        }
        match self.nearest(graph, p, false) {
            Some(n) => (n.dist - self.band(n)).max(0.0),
            None => 0.0,
        }
    }

    /// Whether `p` lies on a sidewalk.
    pub fn on(&self, graph: &Graph, p: [f32; 2]) -> bool {
        self.nearest(graph, p, false)
            .is_some_and(|n| n.dist <= self.band(n))
    }

    /// `p` pulled back onto the sidewalk band (unchanged if on it or nothing is near).
    pub fn keep_on(&self, graph: &Graph, p: [f32; 2]) -> [f32; 2] {
        if !self.active() {
            return p;
        }
        let Some(n) = self.nearest(graph, p, false) else {
            return p;
        };
        let band = self.band(n);
        if n.dist <= band || n.dist < 1e-5 {
            return p;
        }
        let s = self.segs[n.seg];
        let (a, b) = (graph.nodes[s.a as usize], graph.nodes[s.b as usize]);
        let on = [a[0] + (b[0] - a[0]) * n.t, a[1] + (b[1] - a[1]) * n.t];
        let k = band / n.dist;
        [on[0] + (p[0] - on[0]) * k, on[1] + (p[1] - on[1]) * k]
    }
}

impl Crowd {
    /// Sets the sidewalk band ([`super::crowd_way`]): street height and free half width
    /// per node (empty = flat, no band).
    pub fn set_way(&mut self, heights: Vec<f32>, room: Vec<f32>) {
        self.way = Walkway::new(&self.graph, heights, room);
        for i in 0..self.walkers.len() {
            let p = self.walkers[i].pos;
            let lift = if self.walkers[i].state == State::Cross {
                0.0
            } else {
                self.graph.sidewalk_y
            };
            self.walkers[i].ground_y = lift + self.base(p);
        }
    }

    /// Where people are on the roadway (crossing, thrown, dodging, off the sidewalk band):
    /// the AI cars brake for them ([`super::traffic_people`]).
    pub fn road_people(&self) -> Vec<[f32; 2]> {
        let mut out = Vec::new();
        for (i, w) in self.walkers.iter().enumerate() {
            let swims = w.hit.phase == super::crowd_hit::Phase::Water;
            if w.parked || w.mood.rides() || swims {
                continue;
            }
            let lead = w.follow.map_or(i, |(l, _)| l);
            let crossing = self.walkers[lead].state == State::Cross;
            if !crossing && !w.hit.holds() && !self.way.active() {
                continue;
            }
            if super::crowd_visits::pose(self, i).0 == super::crowd_places::Pose::Inside {
                continue;
            }
            let o = super::crowd_social::offset(self, i);
            let p = [w.pos[0] + o[0], w.pos[1] + o[1]];
            let thrown = w.hit.holds() && !self.way.active();
            let on_road = |q| crossing || thrown || self.way.off_by(&self.graph, q) > ROAD_FROM;
            out.extend(w.hit.body(p).into_iter().filter(|&q| on_road(q)));
        }
        out
    }

    /// Where players walk or stand on the roadway.
    pub fn road_players(&self) -> Vec<[f32; 2]> {
        (self.wishes.players.iter())
            .filter(|p| p.mode == super::wishes::ON_FOOT && !self.way.on(&self.graph, p.at))
            .map(|p| p.at)
            .collect()
    }

    /// Height of the street surface under `p` (0 on flat ground).
    pub(super) fn base(&self, p: [f32; 2]) -> f64 {
        ground(&self.way, &self.graph, p)
    }
}

/// Height of the street surface under `p` (0 without heights).
pub(super) fn ground(way: &Walkway, graph: &Graph, p: [f32; 2]) -> f64 {
    way.height_at(graph, p).map_or(0.0, f64::from)
}

#[cfg(test)]
#[path = "crowd_way_tests.rs"]
mod tests;
