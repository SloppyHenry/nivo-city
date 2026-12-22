//! Kinds of street events ([`super::street_events`]) and how often and long they happen.

#[derive(Clone, Copy, PartialEq, Eq, Debug, Hash)]
pub enum Kind {
    Busker,
    Breakdown,
    Quarrel,
    LostDog,
    /// Waves for a ride at the kerb.
    Passenger,
    /// Missed the bus and is in a hurry.
    MissedBus,
}

pub(super) const SCENES: [Kind; 4] = [Kind::Busker, Kind::Breakdown, Kind::Quarrel, Kind::LostDog];

impl Kind {
    /// Number for the game (order of the enum).
    pub fn code(self) -> i64 {
        self as i64
    }

    /// Somebody who wants to be driven somewhere.
    pub fn ride(self) -> bool {
        matches!(self, Kind::Passenger | Kind::MissedBus)
    }

    /// There is a car standing in the street.
    pub fn car(self) -> bool {
        matches!(self, Kind::Breakdown | Kind::Quarrel)
    }

    /// How long (s) it lasts, from and up to.
    pub(super) fn lasts(self) -> (f64, f64) {
        match self {
            Kind::Busker => (90.0, 200.0),
            Kind::Breakdown => (60.0, 150.0),
            Kind::Quarrel => (40.0, 90.0),
            Kind::LostDog => (200.0, 300.0),
            Kind::Passenger => (90.0, 180.0),
            Kind::MissedBus => (60.0, 120.0),
        }
    }

    /// Weight by the hour (0..24).
    pub(super) fn weight(self, hours: f32) -> f32 {
        let within = |a: f32, b: f32| (a..b).contains(&hours);
        let rush = within(7.0, 9.5) || within(16.0, 19.0);
        match self {
            Kind::Busker if within(10.0, 22.0) => 1.0,
            Kind::Busker => 0.0,
            Kind::Breakdown => 0.7,
            Kind::Quarrel if rush => 0.8,
            Kind::Quarrel => 0.3,
            Kind::LostDog if within(7.0, 21.0) => 0.6,
            Kind::LostDog => 0.1,
            _ => 1.0,
        }
    }
}
