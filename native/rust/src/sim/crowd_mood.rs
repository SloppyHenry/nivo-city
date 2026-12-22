//! What a person of the crowd is taken up with besides their own day: a role in a street
//! event ([`super::street_events`]) or riding along in a player's car, and how rain and
//! drink change their walk ([`super::crowd_weather`], [`super::crowd_night`]).

use super::crowd_react::Act;

#[derive(Clone, Copy, PartialEq, Eq, Debug, Default)]
pub enum Role {
    #[default]
    None,
    /// Takes part in a street event and shows this once in place.
    Cast(Act),
    /// Sits in a player's car (invisible, carried along).
    Ride,
}

#[derive(Clone, Copy, Debug)]
pub struct Mood {
    pub role: Role,
    /// Rain at which the umbrella opens; above 1 there is none.
    pub opens_at: f32,
    /// Faster (rain) or slower (drunk) than usual.
    pub rush: f64,
    /// Time (s) still unsteady after a pub visit, and the sideways sway now (m).
    pub drunk: f32,
    pub sway: f32,
    /// Time (s) until thinking about shelter again.
    pub dry_rest: f32,
}

impl Default for Mood {
    fn default() -> Self {
        Self {
            role: Role::None,
            opens_at: 2.0,
            rush: 1.0,
            drunk: 0.0,
            sway: 0.0,
            dry_rest: 0.0,
        }
    }
}

impl Mood {
    /// Has nothing to do with an event or a ride right now.
    pub fn free(&self) -> bool {
        self.role == Role::None
    }

    pub fn rides(&self) -> bool {
        self.role == Role::Ride
    }
}
