//! Parking sites: which bays there are, who stands in them, tickets, payment and barriers.
//!
//! Pure rules without Godot types ([`node`] binds them), the same for server and game. Nothing
//! refers to a map or to one kind of site: a site is a placed model with bays, optionally with
//! barriers and a price. A drive-in cinema (flat price at the entrance), a fire station (bays
//! kept for one vehicle) and a charging park (no barrier, no price) use the same code.
//!
//! Lengths in m, times in seconds of the game clock, prices in CR.

pub(crate) mod barrier;
mod lane;
mod node;
mod occupancy;
mod site;
mod state;
mod stay;
mod ticket;

#[cfg(test)]
mod tests;

/// Why a request was refused; `text` is shown to the player.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Refusal {
    UnknownSite,
    UnknownBay,
    TooFar,
    Full,
    TooTall,
    BayTaken,
    BayReserved,
    DebtOpen,
    NotEnoughMoney,
    NoTicket,
    NothingDue,
    TooMany,
}

impl Refusal {
    pub fn text(self) -> &'static str {
        match self {
            Refusal::UnknownSite => "Diese Parkanlage gibt es nicht",
            Refusal::UnknownBay => "Diesen Stellplatz gibt es nicht",
            Refusal::TooFar => "Dafür bist du zu weit weg",
            Refusal::Full => "Hier ist gerade alles besetzt",
            Refusal::TooTall => "Dein Fahrzeug ist zu hoch für diese Einfahrt",
            Refusal::BayTaken => "Der Stellplatz ist schon belegt",
            Refusal::BayReserved => "Dieser Stellplatz ist reserviert",
            Refusal::DebtOpen => "Bezahle erst, was vom letzten Parken offen ist",
            Refusal::NotEnoughMoney => "Dafür reicht dein Geld nicht",
            Refusal::NoTicket => "Du hast hier keinen Parkschein",
            Refusal::NothingDue => "Es ist nichts zu bezahlen",
            Refusal::TooMany => "Gerade geht das nicht",
        }
    }
}
