//! What the staff say when they are spoken to, by job and by how the works are running.

use serde::Deserialize;
use std::collections::BTreeMap;
use std::sync::LazyLock;

/// German and English.
type Two = [String; 2];

#[derive(Debug, Deserialize)]
pub struct Job {
    /// What they are, as shown behind the name.
    pub title: Two,
    /// State ([`STATES`]) -> answers; without an entry for the state [`NORMAL`] counts.
    pub says: BTreeMap<String, Vec<Two>>,
}

pub const NORMAL: &str = "normal";
/// How a building can be: as always, works at half power, works shut down, alarm.
#[cfg(test)]
pub const STATES: [&str; 4] = [NORMAL, "halb", "aus", "alarm"];

static JOBS: LazyLock<BTreeMap<String, Job>> =
    LazyLock::new(|| serde_json::from_str(include_str!("staff_words.json")).expect("staff_words"));

pub fn job(name: &str) -> Option<&'static Job> {
    JOBS.get(name)
}

#[cfg(test)]
pub fn jobs() -> impl Iterator<Item = (&'static String, &'static Job)> {
    JOBS.iter()
}

/// [title, answer] of `name` in `state`; `turn` goes through the answers one after the other.
pub fn answer(name: &str, state: &str, turn: usize, english: bool) -> Option<[&'static str; 2]> {
    let job = job(name)?;
    let list = job.says.get(state).or_else(|| job.says.get(NORMAL))?;
    let lang = usize::from(english);
    let text = list.get(turn % list.len().max(1))?;
    Some([&job.title[lang], &text[lang]])
}
