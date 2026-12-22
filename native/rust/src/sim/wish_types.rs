//! Players, jobs and outcomes of the small jobs in the street ([`super::wishes`]).

use super::street_events::Kind;

/// How a player is out and about (as `PlayerModeSwitch.Mode`).
pub const ON_FOOT: u8 = 1;
pub const DRIVING: u8 = 2;

/// A player in the street as the crowd knows them.
#[derive(Clone, Debug, Default)]
pub struct Player {
    pub id: String,
    pub at: [f32; 2],
    /// Speed (m/s) between the last two reports.
    pub speed: f32,
    pub mode: u8,
    /// Racing: see [`super::speeding`].
    pub speeding: super::speeding::Record,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Goal {
    /// Stay near the scene for this long (s) in all.
    Stay(f32),
    /// Bring the dog back.
    Dog,
    /// Drive person (walker index) to a place.
    Ride { person: usize, place: usize },
}

#[derive(Clone, Debug)]
pub struct Job {
    pub player: String,
    /// Event it belongs to (0 for rides, which outlive theirs).
    pub event: u32,
    pub kind: Kind,
    /// Resident number of the person who asked.
    pub person: i64,
    pub goal: Goal,
    /// Time (s) since it began, until the pay drops (rides in a hurry), without the player.
    pub time: f32,
    pub limit: f32,
    pub lost: f32,
    /// Full pay.
    pub pay: i64,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum State {
    Taken,
    Done,
    Failed,
}

/// Something for the server to book and to tell a player.
#[derive(Clone, Debug)]
pub struct Outcome {
    pub player: String,
    /// Resident number, -1 if nobody in particular (police).
    pub person: i64,
    pub kind: &'static str,
    pub state: State,
    pub money: i64,
    /// Change of the relationship, of standing and of street cred.
    pub regard: i64,
    pub standing: i64,
    pub cred: i64,
    pub text: String,
    /// Where to go now, if anywhere.
    pub to: Option<[f32; 2]>,
}

/// (stay, pay, regard, standing) of a scene job.
pub(super) fn terms(kind: Kind) -> (f32, i64, i64, i64) {
    match kind {
        Kind::Busker => (20.0, 5, 8, 0),
        Kind::Breakdown => (8.0, 30, 20, 1),
        Kind::Quarrel => (6.0, 10, 10, 1),
        Kind::LostDog => (0.0, 40, 25, 1),
        _ => (0.0, 0, 10, 0),
    }
}
