//! One person of the crowd ([`super::crowd::Crowd`]): what is stored per walker.

use super::crowd_dogs::Dog;
use super::crowd_hit::Hit;
use super::crowd_routine::Resident;
use super::crowd_social::Social;
use super::crowd_visits::Visit;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum State {
    Walk,
    Wait,
    Cross,
    /// Kept for the numbering of `brain_info`; people no longer stop at nodes on a whim.
    Pause,
}

#[derive(Clone, Debug)]
pub struct Walker {
    pub id: i64,
    pub pos: [f32; 2],
    pub heading: [f32; 2],
    pub moving: bool,
    pub speed: f64,
    pub state: State,
    pub current: i32,
    pub target: i32,
    pub previous: i32,
    pub pending: i32,
    /// Waiting at a light: time (s) still to let the row ahead go first once it is green.
    pub pause_left: f64,
    /// Kerb node whose waiting spot this person holds (-1 none), and the spot.
    pub kerb: i32,
    pub wait_spot: [f32; 2],
    /// Point across the street walked to instead of the node ([`super::crowd_kerb::aim`]).
    pub aim: Option<[f32; 2]>,
    /// People in the group this person leads (1 = alone).
    pub party: u8,
    /// Walking faster over a crossing too wide for the green (1 = normal).
    pub hurry: f64,
    pub cw_id: i32,
    /// Companion: leader and offset (sideways, forward).
    pub follow: Option<(usize, [f32; 2])>,
    pub ground_y: f64,
    /// `rotation.y` of the node (stored as f32).
    pub yaw: f32,
    /// Distance walked in the last step (for the walk animation).
    pub moved: f32,
    pub updated: bool,
    /// Making room, greeting, stumbling ([`crowd_social`]).
    pub soc: Social,
    /// The dog on the leash, if any ([`crowd_dogs`]).
    pub dog: Option<Dog>,
    /// Stopping by a place ([`crowd_visits`]) and the time until looking around again.
    pub visit: Option<Visit>,
    pub visit_rest: f32,
    /// Nodes still to walk to the destination, last one next ([`super::crowd_route`]).
    pub route: Vec<i32>,
    /// Node the person is heading for (-1 = picks one freely).
    pub goal: i32,
    /// Standing aside for a chat, a look or the dog ([`super::crowd_chat`]), and the time
    /// (s) until looking around for something to look at again.
    pub stop: Option<super::crowd_chat::Stop>,
    pub look_rest: f32,
    /// Errand of a passer-by ([`super::crowd_trip`]); `None` until planned.
    pub trip: Option<super::crowd_trip::Trip>,
    /// Home, job and day plan ([`crowd_routine`]); `None` for passers-by.
    pub resident: Option<Resident>,
    /// Beyond the budget around the player ([`super::crowd_budget`]): not simulated.
    pub parked: bool,
    /// Jumping aside or knocked over by the player's car ([`super::crowd_hit`]).
    pub hit: Hit,
    /// Reaction to something happening in the street ([`super::crowd_react`]).
    pub react: super::crowd_react::React,
    /// Role in a street event, umbrella, rain and drink ([`super::crowd_mood`]).
    pub mood: super::crowd_mood::Mood,
}
