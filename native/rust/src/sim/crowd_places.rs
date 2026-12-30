//! Places in the city people stop at: shops and pubs they go into, benches and tables
//! they sit at, stops they wait at, posters they read, fountains and bins. The places
//! come from whatever stands in the city (also a city built by the player): each model
//! name is sorted into a [`Kind`]. Every sidewalk node gets a pull from the places around
//! it and the time of day, so busy corners and quiet streets emerge on their own.

use std::collections::HashMap;

use super::crowd::Graph;
pub use super::crowd_classify::classify;
pub use super::crowd_kinds::{Kind, Pose, rule};
use super::crowd_venue;

/// Time of day (hours) as index into [`Rule::day`].
pub fn day_part(hours: f32) -> usize {
    match hours {
        h if !(6.0..22.0).contains(&h) => 0,
        h if h < 11.0 => 1,
        h if h < 17.0 => 2,
        _ => 3,
    }
}

#[derive(Clone, Debug)]
pub struct Place {
    pub kind: Kind,
    /// Where a visitor stands or sits (xz) and the way they face.
    pub spot: [f32; 2],
    pub face: [f32; 2],
    pub users: u8,
    /// Nearest sidewalk node (where people step off toward the place).
    pub node: i32,
    /// People queueing at a counter (walker indices, front first).
    pub line: Vec<usize>,
    /// Taken spots: seats of a bench, standing spots around a counter (bit per spot).
    pub hang: u16,
    /// Marked queue spots in front of the house, door first (empty: along the facade).
    pub queue: Vec<[f32; 2]>,
}

impl Place {
    /// Served over a counter (queue, then eat nearby).
    pub fn counter(&self) -> bool {
        matches!(self.kind, Kind::Snack | Kind::Stall)
    }

    /// People queue here first; the most who do, 0 for no queue.
    pub fn queue_max(&self) -> usize {
        match self.kind {
            Kind::Club => crowd_venue::LINE_MAX,
            _ if self.counter() => super::crowd_visits::LINE_MAX,
            _ => 0,
        }
    }

    /// The queue, if there is one, is as long as it gets.
    pub fn queue_full(&self) -> bool {
        self.queue_max() > 0 && self.line.len() >= self.queue_max()
    }
}

/// Share of the draw places in the open lose at full rain.
const RAIN_KEEPS_OFF: f32 = 0.95;
/// Pull of the places reaches this far (m).
const PULL_RANGE: f32 = 40.0;
const CELL: f32 = 8.0;

#[derive(Default)]
pub struct Places {
    pub list: Vec<Place>,
    grid: HashMap<(i32, i32), Vec<usize>>,
    /// Pull per sidewalk node at the current time of day.
    pub pull: Vec<f32>,
    /// Places in reach of each sidewalk node with their share by distance. Only the time of day
    /// changes afterwards; searching again made the picture stand still at the full hour.
    reach: Vec<Vec<(u32, f32)>>,
    pub hours: f32,
    part: (usize, usize),
    /// People on their way to each place (booked when they decided, not on arrival).
    pub coming: Vec<u8>,
    /// Rain now (0..1): fewer people stop at places in the open.
    pub rain: f32,
    /// The roadways nobody walks over on the way to a place.
    pub roads: super::crowd_roads::Roads,
}

impl Places {
    pub fn new(list: Vec<Place>, graph: &Graph, hours: f32) -> Self {
        let mut grid: HashMap<(i32, i32), Vec<usize>> = HashMap::new();
        for (k, p) in list.iter().enumerate() {
            grid.entry(cell(p.spot)).or_default().push(k);
        }
        let mut out = Self {
            list,
            grid,
            pull: Vec::new(),
            reach: Vec::new(),
            hours,
            part: (day_part(hours), crowd_venue::stage_of_night(hours)),
            coming: Vec::new(),
            rain: 0.0,
            roads: Default::default(),
        };
        out.update_pull(graph);
        out
    }

    /// New time of day; the pull is recomputed when the part of the day changes.
    pub fn set_hours(&mut self, hours: f32, graph: &Graph) {
        self.hours = hours;
        let part = (day_part(hours), crowd_venue::stage_of_night(hours));
        if part != self.part || self.pull.len() != graph.nodes.len() {
            self.part = part;
            self.update_pull(graph);
        }
    }

    /// Places within `range` of `at`.
    pub fn near(&self, at: [f32; 2], range: f32) -> impl Iterator<Item = usize> + '_ {
        let (cx, cz) = cell(at);
        let n = (range / CELL).ceil() as i32;
        (-n..=n)
            .flat_map(move |dx| (-n..=n).map(move |dz| (cx + dx, cz + dz)))
            .filter_map(|c| self.grid.get(&c))
            .flatten()
            .copied()
            .filter(move |&k| {
                let s = self.list[k].spot;
                let (x, z) = (s[0] - at[0], s[1] - at[1]);
                x * x + z * z <= range * range
            })
    }

    /// Whether place `k` has room for one more, counting those on their way.
    pub fn room(&self, k: usize) -> bool {
        let p = &self.list[k];
        let coming = self.coming.get(k).copied().unwrap_or(0) as u16;
        (p.users as u16 + coming) < rule(p.kind).cap as u16
    }

    /// Counts who is on the way to which place: residents to their plan's place, passers
    /// by to the next place of their errand (not yet there).
    pub fn count_coming(&mut self, walkers: &[super::crowd::Walker]) {
        self.coming.clear();
        self.coming.resize(self.list.len(), 0);
        for w in walkers.iter().filter(|w| !w.parked && w.follow.is_none()) {
            let k = match (&w.resident, &w.trip) {
                (Some(r), _) => r.place,
                (None, Some(t)) => t.legs.last().map_or(-1, |&k| k as i32),
                _ => -1,
            };
            if k < 0 || k as usize >= self.list.len() {
                continue;
            }
            if w.visit.as_ref().is_some_and(|v| v.place == k as usize) {
                continue; // there: counted in `users`
            }
            let c = &mut self.coming[k as usize];
            *c = c.saturating_add(1);
        }
    }

    /// How much place `k` draws people right now.
    pub fn weight(&self, k: usize) -> f32 {
        let r = rule(self.list[k].kind);
        let wet = super::crowd_weather::outdoors(self.list[k].kind);
        let dry = if wet {
            1.0 - RAIN_KEEPS_OFF * self.rain
        } else {
            1.0
        };
        r.pull * self.now(self.list[k].kind) * dry
    }

    /// Factor of the time of day for places of `kind`.
    fn now(&self, kind: Kind) -> f32 {
        rule(kind).day[self.part.0] * crowd_venue::busy(kind, self.hours).unwrap_or(1.0)
    }

    /// How much place `k` livens up the sidewalk around it right now (stopping by or
    /// just coming and going).
    fn density(&self, k: usize) -> f32 {
        let kind = self.list[k].kind;
        if matches!(kind, Kind::PubDoor | Kind::Club) {
            return 0.0; // counted by head ([`crowd_venue::budget`])
        }
        let r = rule(kind);
        (r.pull + r.presence) * self.now(self.list[k].kind)
    }

    fn update_pull(&mut self, graph: &Graph) {
        if self.reach.len() != graph.nodes.len() {
            self.reach = graph.nodes.iter().map(|&n| self.in_reach(n)).collect();
        }
        let density: Vec<f32> = (0..self.list.len()).map(|k| self.density(k)).collect();
        let sum = |r: &Vec<(u32, f32)>| r.iter().map(|&(k, w)| density[k as usize] * w).sum();
        self.pull = self.reach.iter().map(sum).collect();
    }

    fn in_reach(&self, n: [f32; 2]) -> Vec<(u32, f32)> {
        self.near(n, PULL_RANGE)
            .map(|k| {
                let s = self.list[k].spot;
                let d = ((s[0] - n[0]).powi(2) + (s[1] - n[1]).powi(2)).sqrt();
                (k as u32, 1.0 - d / PULL_RANGE)
            })
            .collect()
    }
}

fn cell(p: [f32; 2]) -> (i32, i32) {
    ((p[0] / CELL).floor() as i32, (p[1] / CELL).floor() as i32)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn buildings_liven_up_but_draw_nobody_in() {
        let r = rule(Kind::Building);
        assert_eq!(r.pull, 0.0);
        assert_eq!(r.pose, Pose::Inside);
        assert!(r.presence > 0.0);
    }

    #[test]
    fn a_new_hour_pulls_like_a_fresh_start() {
        let place = |kind, x: f32| Place {
            kind,
            spot: [x, 3.0],
            face: [0.0, 1.0],
            users: 0,
            node: 0,
            line: Vec::new(),
            hang: 0,
            queue: Vec::new(),
        };
        let list = || vec![place(Kind::Bar, 5.0), place(Kind::Shop, 21.0)];
        let graph = Graph {
            nodes: vec![[0.0, 0.0], [30.0, 0.0], [300.0, 0.0]],
            ..Default::default()
        };
        let mut day = Places::new(list(), &graph, 14.0);
        let noon = day.pull.clone();
        day.set_hours(23.0, &graph);
        assert_eq!(day.pull, Places::new(list(), &graph, 23.0).pull);
        assert_ne!(day.pull, noon);
        assert_eq!(day.pull[2], 0.0);
    }

    #[test]
    fn bars_draw_at_night_shops_by_day() {
        let now = |k, h| Places::new(Vec::new(), &Graph::default(), h).now(k);
        assert!(now(Kind::Bar, 23.0) > now(Kind::Shop, 23.0));
        assert!(now(Kind::Shop, 14.0) > now(Kind::Bar, 14.0));
    }
}
