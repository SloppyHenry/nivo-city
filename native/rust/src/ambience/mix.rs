//! Target gains per layer from the surroundings, the clock, the weather and the place.

use super::{Gains, KINDS, LAYERS, Layer, Sample};

/// Where the listener is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Place {
    Outside = 0,
    /// In a car: the body muffles a bit.
    Car = 1,
    /// In a flat or building: only a faint rest comes through the windows.
    Indoors = 2,
    /// Main menu background: under the music.
    Menu = 3,
}

impl Place {
    pub fn from_index(i: i64) -> Place {
        match i {
            1 => Place::Car,
            2 => Place::Indoors,
            3 => Place::Menu,
            _ => Place::Outside,
        }
    }

    /// Overall factor (linear amplitude).
    pub fn damping(self) -> f32 {
        match self {
            Place::Outside => 1.0,
            Place::Car => 0.6,
            Place::Indoors => 0.22,
            Place::Menu => 0.7,
        }
    }
}

/// Season of the weather settings.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Season {
    Spring,
    Summer,
    Autumn,
    Winter,
}

impl Season {
    /// From the names of the weather settings (`fruehling` …); unknown = winter (preset).
    pub fn from_name(name: &str) -> Season {
        match name {
            "fruehling" => Season::Spring,
            "sommer" => Season::Summer,
            "herbst" => Season::Autumn,
            _ => Season::Winter,
        }
    }

    /// How many crickets and birds the season has (crickets, birds).
    fn wildlife(self) -> (f32, f32) {
        match self {
            Season::Spring => (0.4, 1.0),
            Season::Summer => (1.0, 0.8),
            Season::Autumn => (0.5, 0.4),
            Season::Winter => (0.0, 0.25),
        }
    }
}

/// Everything besides the position that shapes the mix.
#[derive(Clone, Copy, Debug)]
pub struct Context {
    /// Time of day in hours 0..24.
    pub hours: f32,
    /// Rain and snow 0..1 (weather sample).
    pub rain: f32,
    pub snow: f32,
    pub season: Season,
    pub place: Place,
}

/// Layer gains per district kind ([`super::Kind`] order), linear amplitude.
/// Columns: base, traffic, crowd, residential, industry, crickets, birds, water.
const MIX: [[f32; LAYERS]; KINDS] = [
    [0.60, 0.05, 0.00, 0.25, 0.00, 0.55, 0.45, 0.00], // outskirts
    [0.40, 0.60, 0.50, 0.00, 0.00, 0.00, 0.05, 0.00], // downtown
    [0.50, 0.12, 0.05, 0.70, 0.00, 0.25, 0.30, 0.00], // residential
    [0.40, 0.20, 0.00, 0.00, 0.75, 0.05, 0.05, 0.00], // industry
    [0.35, 0.05, 0.00, 0.00, 0.00, 0.80, 0.75, 0.00], // park
    [0.45, 0.10, 0.05, 0.00, 0.35, 0.00, 0.10, 0.60], // harbour
    [0.45, 0.30, 0.65, 0.10, 0.00, 0.10, 0.15, 0.00], // culture
];

/// Smooth 0..1 ramp between `a` and `b`.
fn ramp(x: f32, a: f32, b: f32) -> f32 {
    let t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// Piecewise daily curves (hours 0..24), each 0..1.
struct Day {
    traffic: f32,
    crowd: f32,
    crickets: f32,
    birds: f32,
}

fn day(h: f32) -> Day {
    let h = h.rem_euclid(24.0);
    // Rush from 6 to 20 h, a calm dip from 1 to 5 h.
    let traffic = 0.45 + 0.55 * (ramp(h, 4.5, 7.0) - ramp(h, 20.0, 23.5)).clamp(0.0, 1.0);
    // People: most in the evening until after midnight, few before dawn, some by day.
    let crowd = if h >= 12.0 {
        0.6 + 0.4 * ramp(h, 17.0, 20.0)
    } else {
        (0.25 + 0.75 * (1.0 - ramp(h, 0.5, 3.0))).max(0.25 + 0.35 * ramp(h, 7.0, 10.0))
    };
    let crickets = ramp(h, 19.0, 21.0).max(1.0 - ramp(h, 4.0, 6.0));
    let birds =
        (ramp(h, 4.0, 5.5) - ramp(h, 7.5, 9.0) * 0.6 - ramp(h, 18.0, 20.0) * 0.4).clamp(0.0, 1.0);
    Day {
        traffic,
        crowd,
        crickets,
        birds,
    }
}

/// Target gains for the surroundings `s` in the context `ctx`. The total power never
/// exceeds 1, so the mix is never louder than the old single ambience loop.
pub fn target_gains(s: &Sample, ctx: &Context) -> Gains {
    let mut g = [0.0f32; LAYERS];
    for (k, share) in s.kinds.iter().enumerate() {
        for l in 0..LAYERS {
            g[l] += share * MIX[k][l];
        }
    }
    let soft = |x: f32, full: f32| ramp(x, 0.0, full);
    g[Layer::Water as usize] = g[Layer::Water as usize].max(0.8 * soft(s.water, 0.3));
    g[Layer::Traffic as usize] = g[Layer::Traffic as usize].max(0.55 * soft(s.busy, 0.35));
    let green = 0.7 * soft(s.green, 0.4);
    g[Layer::Crickets as usize] = g[Layer::Crickets as usize].max(green);
    g[Layer::Birds as usize] = g[Layer::Birds as usize].max(green);

    let d = day(ctx.hours);
    let (crickets, birds) = ctx.season.wildlife();
    let rain = ctx.rain.clamp(0.0, 1.0);
    let snow = ctx.snow.clamp(0.0, 1.0);
    let wet = (1.0 - rain).powi(2);
    g[Layer::Traffic as usize] *= d.traffic * (1.0 - 0.4 * snow);
    g[Layer::Crowd as usize] *= d.crowd * (1.0 - 0.6 * rain) * (1.0 - 0.5 * snow);
    g[Layer::Crickets as usize] *= d.crickets * crickets * wet * (1.0 - snow);
    g[Layer::Birds as usize] *= d.birds * birds * wet;
    // Snow swallows sound: everything a bit quieter.
    let place = ctx.place.damping() * (1.0 - 0.25 * snow);
    let power: f32 = g.iter().map(|v| v * v).sum();
    let norm = if power > 1.0 {
        power.sqrt().recip()
    } else {
        1.0
    };
    for v in g.iter_mut() {
        *v = (*v * norm * place).clamp(0.0, 1.0);
    }
    g
}
