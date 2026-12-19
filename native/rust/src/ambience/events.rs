//! Sparse one-shot sounds per district: a distant train, a ship's horn, an owl, a dog.
//! Chance per second from the surroundings; the dice roll comes from the caller's RNG.

use super::{Context, Kind, Place, Sample};

/// Single events; the index is the sound slot in GDScript.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Event {
    Train = 0,
    ShipHorn = 1,
    Owl = 2,
    Dog = 3,
}

/// Number of events ([`Event`]).
pub const EVENT_COUNT: usize = 4;

/// Mean seconds between two events of a kind at full weight.
const MEAN_GAP: [f32; EVENT_COUNT] = [80.0, 120.0, 70.0, 75.0];
/// No two events closer than this (seconds).
pub const COOLDOWN: f32 = 25.0;

/// Keeps the pause since the last event.
#[derive(Clone, Debug, Default)]
pub struct EventClock {
    since: f32,
}

fn night(h: f32) -> bool {
    let h = h.rem_euclid(24.0);
    !(5.0..20.0).contains(&h)
}

/// Weight 0..1 of each event at the surroundings `s` in `ctx`.
pub fn weights(s: &Sample, ctx: &Context) -> [f32; EVENT_COUNT] {
    let k = |kind: Kind| s.kinds[kind as usize];
    let dry = (1.0 - ctx.rain).clamp(0.0, 1.0);
    let train = (s.rail * 6.0).min(1.0).max(0.3 * k(Kind::Downtown));
    let ship = (k(Kind::Harbor) + s.water).min(1.0);
    let wild = (k(Kind::Park) + s.green + 0.5 * k(Kind::Outskirts)).min(1.0);
    let owl = if night(ctx.hours) { wild * dry } else { 0.0 };
    let dog = (k(Kind::Residential) + 0.5 * k(Kind::Outskirts)).min(1.0) * dry;
    let mut w = [train, ship, owl, dog];
    if ctx.place == Place::Indoors {
        for v in w.iter_mut() {
            *v *= 0.3;
        }
    }
    w
}

impl EventClock {
    /// Advances `dt` seconds; returns the event that happens now for the roll `roll`
    /// (uniform 0..1) or `None`.
    pub fn pick(&mut self, s: &Sample, ctx: &Context, roll: f32, dt: f32) -> Option<Event> {
        self.since += dt.max(0.0);
        if self.since < COOLDOWN {
            return None;
        }
        let w = weights(s, ctx);
        let mut sum = 0.0;
        for (i, weight) in w.iter().enumerate() {
            sum += dt * weight / MEAN_GAP[i];
            if roll < sum {
                self.since = 0.0;
                return Some([Event::Train, Event::ShipHorn, Event::Owl, Event::Dog][i]);
            }
        }
        None
    }
}
