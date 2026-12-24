//! Every evening there is a concert: a support act, then the main band. By day the walls
//! outside go through all bands, from the afternoon on they announce tonight's.

use crate::sim::night_stands::mix;

/// Bands, as the pictures in `assets/textures/konzert` name them. All of them are invented and
/// never credited for a track that exists.
pub const BANDS: [&str; 8] = [
    "neonkutter",
    "betonfalter",
    "donnerkiosk",
    "blockfuchs",
    "zuckerorbit",
    "eisenkauz",
    "kater",
    "pixelpudel",
];
const N: usize = BANDS.len();

/// The arena's day begins at this hour, so a concert past midnight still belongs to its evening.
const DAWN: f64 = 6.0;
/// Hours, counted on past 24.
const TONIGHT: f64 = 16.0;
const DOORS: f64 = 19.0;
const SUPPORT: f64 = 20.0;
const MAIN: f64 = 21.0;
const END: f64 = 24.0;
const EMPTY: f64 = 24.75;
/// How full the arena is when the support act starts.
const EARLY: f64 = 0.8;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Phase {
    Closed,
    Doors,
    Support,
    Main,
    Leaving,
}

impl Phase {
    pub fn name(self) -> &'static str {
        match self {
            Phase::Closed => "zu",
            Phase::Doors => "einlass",
            Phase::Support => "vorband",
            Phase::Main => "konzert",
            Phase::Leaving => "auslass",
        }
    }
}

/// What goes on in the arena right now; bands are places in [`BANDS`].
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Moment {
    pub evening: i64,
    pub phase: Phase,
    pub main: usize,
    pub support: usize,
    /// On the screens inside and on those outside.
    pub stage: usize,
    pub outside: usize,
    /// Share of the audience that is there (0..1).
    pub fill: f64,
    /// How much the audience moves (0..1).
    pub energy: f64,
}

/// The bands of round `round` (one round = every band once), in a mixed order.
fn round_of(seed: u64, round: i64) -> [usize; N] {
    let mut order: [usize; N] = std::array::from_fn(|i| i);
    for i in (1..N).rev() {
        order.swap(
            i,
            (mix(seed, round as u64, i as u64) % (i as u64 + 1)) as usize,
        );
    }
    order
}

/// Main band of `evening`: every band once per round, never two evenings in a row.
fn main_band(seed: u64, evening: i64) -> usize {
    let (round, k) = (evening.div_euclid(N as i64), evening.rem_euclid(N as i64));
    let mut order = round_of(seed, round);
    // The last one of a round is never touched here, so the round before is known as it is.
    if order[0] == round_of(seed, round - 1)[N - 1] {
        order.swap(0, 1);
    }
    order[k as usize]
}

/// The arena `seed` at `hours`: hours of the game clock since the start, not cut to a day.
pub fn moment(seed: u64, hours: f64) -> Moment {
    let evening = ((hours - DAWN) / 24.0).floor() as i64;
    let h = hours - evening as f64 * 24.0;
    let main = main_band(seed, evening);
    let other = (mix(seed, evening as u64, 77) % (N as u64 - 1)) as usize;
    let support = (main + 1 + other) % N;
    let phase = match h {
        _ if h < DOORS || h >= EMPTY => Phase::Closed,
        _ if h < SUPPORT => Phase::Doors,
        _ if h < MAIN => Phase::Support,
        _ if h < END => Phase::Main,
        _ => Phase::Leaving,
    };
    let along = |from: f64, to: f64| ((h - from) / (to - from)).clamp(0.0, 1.0);
    let (fill, energy) = match phase {
        Phase::Closed => (0.0, 0.0),
        Phase::Doors => (EARLY * along(DOORS, SUPPORT), 0.1),
        Phase::Support => (EARLY + (1.0 - EARLY) * along(SUPPORT, MAIN), 0.5),
        Phase::Main => (1.0, 1.0),
        Phase::Leaving => (1.0 - along(END, EMPTY), 0.1),
    };
    let slot = (h - DAWN) / (TONIGHT - DAWN) * N as f64;
    let outside = if h < TONIGHT {
        (main + 1 + slot as usize) % N
    } else {
        main
    };
    Moment {
        evening,
        phase,
        main,
        support,
        stage: if phase == Phase::Support {
            support
        } else {
            main
        },
        outside,
        fill,
        energy,
    }
}
