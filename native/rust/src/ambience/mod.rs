//! District ambience: which mix of sound layers plays at the listener's position.
//!
//! The map is rasterised once into a coarse grid (district kind per cell plus water, green
//! and busy-road flags). A few times per second the listener's surroundings are sampled
//! with a soft disk, mixed with the time of day, weather and place (outside, car, indoors)
//! into target gains per layer, and faded with a rate limit and a dead band so district
//! borders never jump. GDScript only plays the loops ([`node::AmbienceNative`]).

mod events;
mod fader;
mod grid;
mod mix;
mod node;
#[cfg(test)]
mod tests;
mod voices;

pub use events::EventClock;
pub use fader::Fader;
pub use grid::{Sample, SoundGrid};
pub use mix::{Context, Place, Season, target_gains};
pub use voices::assign_voices;

/// Sound layers in playback order; the index is the loop player's slot in GDScript.
#[allow(dead_code)] // Some layers are only addressed by index (GDScript slots, mix table).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Layer {
    /// Quiet distant city: always there, the old global loop.
    Base = 0,
    /// Steady traffic: downtown and along main roads.
    Traffic = 1,
    /// Voices and bustle of a busy street.
    Crowd = 2,
    /// Calm residential night: distant cars, a window, a door.
    Residential = 3,
    /// Machine hum and ventilation.
    Industry = 4,
    /// Crickets on summer nights in parks and gardens.
    Crickets = 5,
    /// Birds at dawn and during the day.
    Birds = 6,
    /// Small waves at the shore.
    Water = 7,
}

/// Number of layers ([`Layer`]).
pub const LAYERS: usize = 8;

/// Gains per layer (linear amplitude, 1 = today's single ambience loop).
pub type Gains = [f32; LAYERS];

/// Kind of district a map area stands for.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    /// No area: edge of the city, fields, outskirts.
    Outskirts = 0,
    /// Busy centre: towers, station, nightlife.
    Downtown = 1,
    /// Old town, blocks, suburbs.
    Residential = 2,
    /// Factories, depots.
    Industry = 3,
    /// City park, woods, gardens.
    Park = 4,
    /// Harbour and shore.
    Harbor = 5,
    /// Culture mile: squares, cafes, fewer cars.
    Culture = 6,
}

/// Number of district kinds ([`Kind`]).
pub const KINDS: usize = 7;

impl Kind {
    /// All kinds by index.
    pub const ALL: [Kind; KINDS] = [
        Kind::Outskirts,
        Kind::Downtown,
        Kind::Residential,
        Kind::Industry,
        Kind::Park,
        Kind::Harbor,
        Kind::Culture,
    ];

    /// The kind of a map area by its name (built-in names first, then keywords so areas
    /// of editor maps get a sensible kind too).
    pub fn from_name(name: &str) -> Kind {
        let n = name
            .to_uppercase()
            .replace('Ü', "UE")
            .replace('Ö', "OE")
            .replace('Ä', "AE");
        const RULES: [(&str, Kind); 23] = [
            ("FLUGHAFEN", Kind::Industry),
            ("HAFEN", Kind::Harbor),
            ("UFER", Kind::Harbor),
            ("STRAND", Kind::Harbor),
            ("HARBOR", Kind::Harbor),
            ("INDUSTR", Kind::Industry),
            ("GEWERBE", Kind::Industry),
            ("FABRIK", Kind::Industry),
            ("PARK", Kind::Park),
            ("GRUEN", Kind::Park),
            ("WALD", Kind::Park),
            ("GARTEN", Kind::Park),
            ("KULTUR", Kind::Culture),
            ("THEATER", Kind::Culture),
            ("TUERME", Kind::Downtown),
            ("BAHNHOF", Kind::Downtown),
            ("ZENTRUM", Kind::Downtown),
            ("INNENSTADT", Kind::Downtown),
            ("CITY", Kind::Downtown),
            ("WOHN", Kind::Residential),
            ("ALTSTADT", Kind::Residential),
            ("SIEDLUNG", Kind::Residential),
            ("VIERTEL", Kind::Residential),
        ];
        for (key, kind) in RULES {
            if n.contains(key) {
                return kind;
            }
        }
        // Everything else built up (slums, south town, …) sounds like living quarters.
        if n.trim().is_empty() {
            Kind::Outskirts
        } else {
            Kind::Residential
        }
    }
}
