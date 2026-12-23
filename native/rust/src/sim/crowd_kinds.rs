//! The kinds of places in the city ([`super::crowd_places`]) and how each of them behaves:
//! how much it draws people, when, how many, how long and what they do there.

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
