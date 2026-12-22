//! Places in the city people stop at: shops and pubs they go into, benches and tables
//! they sit at, stops they wait at, posters they read, fountains and bins. The places
//! come from whatever stands in the city (also a city built by the player): each model
//! name is sorted into a [`Kind`]. Every sidewalk node gets a pull from the places around
//! it and the time of day, so busy corners and quiet streets emerge on their own.

use std::collections::HashMap;

use super::crowd::Graph;
pub use super::crowd_classify::classify;
use super::crowd_venue;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Kind {
    Shop,
    Food,
    Bar,
    Bench,
    Table,
    Stop,
    Poster,
    Bin,
    Fountain,
    Play,
    /// Market stalls and kiosks people browse at.
    Stall,
    /// Monuments, plaza fountains, clock columns people meet or look at.
    Sight,
    /// Snack bars and kiosks served over a counter: people queue, then eat standing in
    /// little groups or on a bench nearby ([`super::crowd_visits`]).
    Snack,
    /// Homes residents live in ([`super::crowd_routine`]); nobody drops in on a whim.
    Home,
    /// Any other building (offices, town halls, churches …): nobody drops in, but people
    /// come and go there, so the street in front is livelier than an empty one.
    Building,
    /// In front of a building or home: people linger and chat ([`super::crowd_doorstep`]).
    Doorstep,
    /// In front of a pub: groups stand and talk at night ([`super::crowd_night`]).
    PubDoor,
    /// Clubs: a queue at the door ([`super::crowd_venue`]), then people go inside.
    Club,
}

/// What people do at a place: go inside, sit down, stand and look, bend down.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Pose {
    None = 0,
    Stand = 1,
    Sit = 2,
    Inside = 3,
    Bend = 4,
    /// Standing and talking (hands move).
    Talk = 5,
    /// Standing and eating (hand to mouth now and then).
    Eat = 6,
    /// Standing aside looking at something: a shop window, a poster, the phone.
    Look = 7,
}

/// Behaviour of a kind: pull (people stop by), presence (people walk past and linger
/// nearby without stopping in), both scaled per time of day (night, morning, day,
/// evening), people at once, stay (s) and pose.
pub struct Rule {
    pub pull: f32,
    pub presence: f32,
    pub day: [f32; 4],
    pub cap: u8,
    pub stay: (f32, f32),
    pub pose: Pose,
}

/// How much an ordinary building or a home livens up the sidewalk in front of it.
const BUILDING_PRESENCE: f32 = 0.6;
const HOME_PRESENCE: f32 = 0.4;

pub fn rule(k: Kind) -> Rule {
    let r = |pull, day, cap, stay, pose| Rule {
        pull,
        presence: 0.0,
        day,
        cap,
        stay,
        pose,
    };
    match k {
        Kind::Shop => r(3.0, [0.05, 0.7, 1.0, 0.6], 6, (25.0, 80.0), Pose::Inside),
        Kind::Food => r(3.0, [0.4, 0.6, 1.0, 1.3], 8, (40.0, 140.0), Pose::Inside),
        // Venues of the night: times the opening hours ([`super::crowd_venue::busy`]).
        Kind::Bar => r(3.0, [1.8; 4], 12, (60.0, 180.0), Pose::Inside),
        Kind::Bench => r(1.0, [0.2, 0.8, 1.0, 0.7], 2, (15.0, 60.0), Pose::Sit),
        Kind::Table => r(1.0, [0.1, 0.6, 1.0, 0.6], 4, (20.0, 70.0), Pose::Sit),
        Kind::Stop => r(0.8, [0.3, 1.0, 0.8, 0.8], 4, (10.0, 40.0), Pose::Stand),
        Kind::Poster => r(0.4, [0.5, 1.0, 1.0, 1.0], 2, (4.0, 10.0), Pose::Stand),
        Kind::Bin => r(0.3, [1.0, 1.0, 1.0, 1.0], 1, (1.5, 3.0), Pose::Bend),
        Kind::Fountain => r(0.5, [0.1, 0.8, 1.2, 0.6], 1, (3.0, 6.0), Pose::Bend),
        Kind::Play => r(0.8, [0.0, 0.6, 1.0, 0.3], 4, (15.0, 50.0), Pose::Stand),
        Kind::Stall => r(2.0, [0.0, 1.0, 1.0, 0.6], 4, (10.0, 40.0), Pose::Stand),
        Kind::Sight => r(1.2, [0.3, 0.8, 1.0, 1.0], 6, (8.0, 30.0), Pose::Stand),
        Kind::Snack => r(2.5, [0.5, 0.6, 1.0, 1.3], 10, (30.0, 90.0), Pose::Stand),
        Kind::Home => Rule {
            presence: HOME_PRESENCE,
            ..r(0.0, [0.3, 0.8, 0.6, 1.0], 255, (1.0, 1.0), Pose::Inside)
        },
        Kind::Doorstep => r(0.4, [0.1, 0.7, 1.0, 0.9], 2, (12.0, 45.0), Pose::Stand),
        Kind::PubDoor => r(1.4, [3.2; 4], 4, (30.0, 110.0), Pose::Talk),
        Kind::Club => r(3.0, [2.2; 4], 30, (80.0, 220.0), Pose::Inside),
        // Passers-by go in at the end of an errand ([`super::crowd_trip`]).
        Kind::Building => Rule {
            presence: BUILDING_PRESENCE,
            ..r(0.0, [0.15, 0.9, 1.0, 0.7], 255, (1.0, 1.0), Pose::Inside)
        },
    }
}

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
        let r = rule(self.list[k].kind);
        (r.pull + r.presence) * self.now(self.list[k].kind)
    }

    fn update_pull(&mut self, graph: &Graph) {
        let pull: Vec<f32> = graph
            .nodes
            .iter()
            .map(|&n| {
                self.near(n, PULL_RANGE)
                    .map(|k| {
                        let s = self.list[k].spot;
                        let d = ((s[0] - n[0]).powi(2) + (s[1] - n[1]).powi(2)).sqrt();
                        self.density(k) * (1.0 - d / PULL_RANGE)
                    })
                    .sum()
            })
            .collect();
        self.pull = pull;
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
    fn bars_draw_at_night_shops_by_day() {
        let now = |k, h| Places::new(Vec::new(), &Graph::default(), h).now(k);
        assert!(now(Kind::Bar, 23.0) > now(Kind::Shop, 23.0));
        assert!(now(Kind::Shop, 14.0) > now(Kind::Bar, 14.0));
    }
}
