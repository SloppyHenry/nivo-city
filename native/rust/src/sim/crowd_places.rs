//! Places in the city people stop at: shops and pubs they go into, benches and tables
//! they sit at, stops they wait at, posters they read, fountains and bins. The places
//! come from whatever stands in the city (also a city built by the player): each model
//! name is sorted into a [`Kind`]. Every sidewalk node gets a pull from the places around
//! it and the time of day, so busy corners and quiet streets emerge on their own.

use std::collections::HashMap;

use super::crowd::Graph;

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
    /// Homes residents live in ([`super::crowd_routine`]); nobody drops in on a whim.
    Home,
}

/// What people do at a place: go inside, sit down, stand and look, bend down.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Pose {
    None = 0,
    Stand = 1,
    Sit = 2,
    Inside = 3,
    Bend = 4,
}

/// Behaviour of a kind: pull, pull per time of day (night, morning, day, evening),
/// people at once, stay (s) and pose.
pub struct Rule {
    pub pull: f32,
    pub day: [f32; 4],
    pub cap: u8,
    pub stay: (f32, f32),
    pub pose: Pose,
}

pub fn rule(k: Kind) -> Rule {
    let r = |pull, day, cap, stay, pose| Rule {
        pull,
        day,
        cap,
        stay,
        pose,
    };
    match k {
        Kind::Shop => r(3.0, [0.05, 0.7, 1.0, 0.6], 6, (25.0, 80.0), Pose::Inside),
        Kind::Food => r(3.0, [0.4, 0.6, 1.0, 1.3], 8, (40.0, 140.0), Pose::Inside),
        Kind::Bar => r(3.0, [1.0, 0.0, 0.2, 1.3], 10, (60.0, 180.0), Pose::Inside),
        Kind::Bench => r(1.0, [0.2, 0.8, 1.0, 0.7], 2, (15.0, 60.0), Pose::Sit),
        Kind::Table => r(1.0, [0.1, 0.6, 1.0, 0.6], 4, (20.0, 70.0), Pose::Sit),
        Kind::Stop => r(0.8, [0.3, 1.0, 0.8, 0.8], 4, (10.0, 40.0), Pose::Stand),
        Kind::Poster => r(0.4, [0.5, 1.0, 1.0, 1.0], 2, (4.0, 10.0), Pose::Stand),
        Kind::Bin => r(0.3, [1.0, 1.0, 1.0, 1.0], 1, (1.5, 3.0), Pose::Bend),
        Kind::Fountain => r(0.5, [0.1, 0.8, 1.2, 0.6], 1, (3.0, 6.0), Pose::Bend),
        Kind::Play => r(0.8, [0.0, 0.6, 1.0, 0.3], 4, (15.0, 50.0), Pose::Stand),
        Kind::Stall => r(2.0, [0.0, 1.0, 1.0, 0.6], 4, (10.0, 40.0), Pose::Stand),
        Kind::Sight => r(1.2, [0.3, 0.8, 1.0, 1.0], 6, (8.0, 30.0), Pose::Stand),
        Kind::Home => r(0.0, [0.0; 4], 255, (1.0, 1.0), Pose::Inside),
    }
}

/// Kind of a model ("group/name" or just the name); `None` for everything else.
pub fn classify(model: &str) -> Option<Kind> {
    let name = model.rsplit('/').next().unwrap_or(model);
    let has = |words: &[&str]| words.iter().any(|w| name.contains(w));
    Some(
        if has(&["laden", "baecker", "buch", "galerie", "pfandhaus"]) {
            Kind::Shop
        } else if has(&["cafe", "diner", "imbiss"]) {
            Kind::Food
        } else if name.ends_with("_bar") || name == "bar" {
            Kind::Bar
        } else if has(&["parkbank"]) {
            Kind::Bench
        } else if has(&["picknicktisch"]) {
            Kind::Table
        } else if has(&["bushaltestelle"]) {
            Kind::Stop
        } else if has(&["litfass"]) {
            Kind::Poster
        } else if has(&["muelleimer"]) {
            Kind::Bin
        } else if has(&["trinkbrunnen"]) {
            Kind::Fountain
        } else if has(&["marktstand", "kiosk"]) {
            Kind::Stall
        } else if has(&["brunnen", "denkmal", "uhrensaeule"]) {
            Kind::Sight
        } else if has(&[
            "rutsche",
            "schaukel",
            "wippe",
            "sandkasten",
            "tischtennis",
            "pavillon",
        ]) {
            Kind::Play
        } else if has(&[
            "wohn",
            "reihenhaus",
            "landhaus",
            "holzhaus",
            "bungalow",
            "villa",
            "veranda",
            "vorstadt_",
            "mietshaus",
            "altbau",
        ]) {
            Kind::Home
        } else {
            return None;
        },
    )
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
}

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
    part: usize,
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
            part: day_part(hours),
        };
        out.update_pull(graph);
        out
    }

    /// New time of day; the pull is recomputed when the part of the day changes.
    pub fn set_hours(&mut self, hours: f32, graph: &Graph) {
        self.hours = hours;
        if day_part(hours) != self.part || self.pull.len() != graph.nodes.len() {
            self.part = day_part(hours);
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

    /// How much place `k` draws people right now.
    pub fn weight(&self, k: usize) -> f32 {
        let r = rule(self.list[k].kind);
        r.pull * r.day[self.part]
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
                        self.weight(k) * (1.0 - d / PULL_RANGE)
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
    fn models_are_sorted_into_kinds() {
        assert_eq!(classify("haeuser/stadthaus_laden"), Some(Kind::Shop));
        assert_eq!(classify("altstadt/haus_bar"), Some(Kind::Bar));
        assert_eq!(classify("kulturmeile/cafe"), Some(Kind::Food));
        assert_eq!(classify("parkbank"), Some(Kind::Bench));
        assert_eq!(classify("haeuser/wohnhaus"), Some(Kind::Home));
        assert_eq!(classify("haeuser/reihenhaus2_1"), Some(Kind::Home));
        assert_eq!(classify("baeume/eiche"), None);
        assert_eq!(classify("plaetze/zeitungskiosk"), Some(Kind::Stall));
        assert_eq!(classify("plaetze/brunnen"), Some(Kind::Sight));
        assert_eq!(classify("park/trinkbrunnen"), Some(Kind::Fountain));
    }

    #[test]
    fn bars_draw_at_night_shops_by_day() {
        let (bar, shop) = (rule(Kind::Bar), rule(Kind::Shop));
        assert!(bar.day[day_part(23.0)] > shop.day[day_part(23.0)]);
        assert!(shop.day[day_part(14.0)] > bar.day[day_part(14.0)]);
    }
}
