//! The staff of the buildings as written down in `staff.json` and `staff_ways.json`.

use serde::Deserialize;
use std::collections::BTreeMap;
use std::sync::LazyLock;

pub type P3 = [f64; 3];

/// One place of a round.
#[derive(Clone, Debug, Deserialize)]
pub struct Stop {
    /// What they do there (clip of the figures).
    pub clip: String,
    /// Feet, or the middle of the cushion of a seat.
    pub at: P3,
    #[serde(default)]
    pub seat: bool,
    /// Point on the ground (x, z) they look at.
    pub to: [f64; 2],
    /// How long (s).
    #[serde(rename = "s")]
    pub stay: f64,
    /// Where they run to in an alarm.
    #[serde(default)]
    pub alarm: bool,
}

#[derive(Clone, Debug, Deserialize)]
pub struct Person {
    /// Key of [`super::words`].
    pub job: String,
    /// Clothes, see `StaffLook` in the game.
    pub dress: String,
    pub round: Vec<Stop>,
    /// What they do at their place in an alarm.
    #[serde(default = "on_the_radio")]
    pub alarm_clip: String,
}

fn on_the_radio() -> String {
    "funken-loop".into()
}

/// From a stop to the next one: where on the floor they really are and the corners of the way.
#[derive(Clone, Debug, Default, Deserialize)]
pub struct Leg {
    pub at: P3,
    #[serde(default)]
    pub way: Vec<P3>,
    /// Where one stands beside the seat.
    #[serde(default)]
    pub beside: Option<P3>,
}

/// A person with a round that can be walked.
pub struct Duty {
    pub person: Person,
    pub legs: Vec<Leg>,
}

static PLANS: LazyLock<BTreeMap<String, Vec<Duty>>> = LazyLock::new(|| {
    let people: BTreeMap<String, Vec<Person>> =
        serde_json::from_str(include_str!("staff.json")).expect("staff.json");
    let mut ways: BTreeMap<String, Vec<Vec<Leg>>> =
        serde_json::from_str(include_str!("staff_ways.json")).expect("staff_ways.json");
    (people.into_iter())
        .map(|(model, list)| {
            let known = ways.remove(&model).unwrap_or_default();
            (model, join(list, known))
        })
        .collect()
});

/// Without a way of their own they stay at the first place.
fn join(people: Vec<Person>, mut ways: Vec<Vec<Leg>>) -> Vec<Duty> {
    (people.into_iter().enumerate())
        .map(|(i, mut person)| {
            let legs = ways.get_mut(i).map(std::mem::take).unwrap_or_default();
            if legs.len() == person.round.len() {
                return Duty { person, legs };
            }
            person.round.truncate(1);
            let legs = (person.round.iter())
                .map(|s| Leg {
                    at: s.at,
                    way: Vec::new(),
                    beside: None,
                })
                .collect();
            Duty { person, legs }
        })
        .collect()
}

pub fn models() -> impl Iterator<Item = &'static String> {
    PLANS.keys()
}

/// The staff of `model`, empty for most buildings.
pub fn of(model: &str) -> &'static [Duty] {
    PLANS.get(model).map_or(&[], Vec::as_slice)
}

/// All clips the plans name, each once, in a fixed order.
pub fn clips() -> &'static [String] {
    static ALL: LazyLock<Vec<String>> = LazyLock::new(|| {
        let mut out: Vec<String> = (PLANS.values().flatten())
            .flat_map(|d| {
                let stops = d.person.round.iter().map(|s| s.clip.clone());
                stops.chain([d.person.alarm_clip.clone()])
            })
            .collect();
        out.sort();
        out.dedup();
        out
    });
    &ALL
}
