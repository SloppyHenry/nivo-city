//! How a player's pet follows: beside the owner on the leash like the citizens' dogs
//! (`crowd_dog_walk.rs`), stopping, sniffing and sitting down when the owner waits, and each
//! kind with its quirk: the cat dawdles, the hedgehog is slow and catches up in a hurry, the
//! donkey balks now and then, the mouse sits on the shoulder. Only pets of players run this,
//! one per figure; the body follows in GDScript (`PetBody`).

use super::crowd_dog_walk::{AHEAD, LEASH, SIDE, toward};
use super::crowd_dogs::SNIFF_TIME;
use super::crowd_social::{dot, norm, sub};
use super::rng::GodotRng;

/// What the pet is doing; the numbers go to GDScript.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Act {
    Walk = 0,
    Stand = 1,
    Sniff = 2,
    Sit = 3,
    Balk = 4,
    Shoulder = 5,
}

/// The quirk of a kind (`eigenheit` in `haustiere.json`).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Quirk {
    Sniffs,
    Dawdles,
    Slow,
    Balks,
    Shoulder,
}

impl Quirk {
    pub fn of(name: &str) -> Quirk {
        match name {
            "troedeln" => Quirk::Dawdles,
            "langsam" => Quirk::Slow,
            "bocken" => Quirk::Balks,
            "schulter" => Quirk::Shoulder,
            _ => Quirk::Sniffs,
        }
    }
}

/// Below this owner speed (m/s) the owner counts as standing.
const OWNER_STILL: f32 = 0.2;
/// Least trot of a pet and how much faster than its pace it runs to catch up (m/s, factor).
const MIN_PACE: f32 = 0.7;
const CATCH_UP: f32 = 2.2;
/// Free followers keep this distance; beyond it they run.
const FREE_NEAR: f32 = 1.2;
const FREE_FAR: f32 = 3.5;
/// Farther than this (a ride, a door, a lift) the pet is put beside the owner at once.
const JUMP: f32 = 12.0;
/// Seconds of waiting before the pet sits down.
const SIT_AFTER: f32 = 4.0;
/// Chances per second while walking: dog sniffs, cat stops, donkey balks.
const SNIFF_RATE: f64 = 0.05;
const DAWDLE_RATE: f64 = 0.08;
const BALK_RATE: f64 = 0.03;
const DAWDLE_TIME: (f64, f64) = (1.0, 2.5);
const BALK_TIME: (f64, f64) = (1.5, 3.0);
/// Stretch of the leash while the donkey balks, before it gives in.
const BALK_STRETCH: f32 = 1.35;
/// Seconds between sounds (random in this span).
const SOUND_EVERY: (f64, f64) = (18.0, 45.0);
/// Rest after a quirk so it stays occasional (s).
const QUIRK_REST: f32 = 8.0;

/// One following pet.
#[derive(Clone, Debug)]
pub struct PetWalk {
    pub pos: [f32; 2],
    pub act: Act,
    quirk: Quirk,
    /// Pace relative to the owner and the size scale (bigger pets keep more room).
    tempo: f32,
    size: f32,
    leashed: bool,
    left: f32,
    rest: f32,
    still: f32,
    sound_in: f32,
    placed: bool,
    rng: GodotRng,
}

impl PetWalk {
    pub fn new(quirk: Quirk, tempo: f32, size: f32, leashed: bool, seed: u64) -> PetWalk {
        let mut rng = GodotRng::new(seed);
        let sound_in = rng.randf_range(SOUND_EVERY.0, SOUND_EVERY.1) as f32;
        PetWalk {
            pos: [0.0, 0.0],
            act: if quirk == Quirk::Shoulder {
                Act::Shoulder
            } else {
                Act::Walk
            },
            quirk,
            tempo,
            size: size.max(0.3),
            leashed,
            left: 0.0,
            rest: QUIRK_REST,
            still: 0.0,
            sound_in,
            placed: false,
            rng,
        }
    }

    /// Leash length or free distance for this pet.
    pub fn reach(&self) -> f32 {
        if self.leashed {
            LEASH * self.size.max(1.0)
        } else {
            FREE_FAR
        }
    }

    /// The spot beside the owner the pet walks to.
    pub fn rest_spot(&self, owner: [f32; 2], heading: [f32; 2]) -> [f32; 2] {
        let s = self.size.max(1.0);
        [
            owner[0] + heading[0] * AHEAD + heading[1] * SIDE * s,
            owner[1] + heading[1] * AHEAD - heading[0] * SIDE * s,
        ]
    }

    /// One step; returns true when the pet makes its sound in this step.
    pub fn step(&mut self, owner: [f32; 2], heading: [f32; 2], speed: f32, dt: f32) -> bool {
        let heading = norm(heading);
        let spot = self.rest_spot(owner, heading);
        let far = sub(self.pos, owner);
        if !self.placed || dot(far, far) > JUMP * JUMP {
            self.pos = spot;
            self.placed = true;
        }
        let sound = self.tick_sound(dt);
        if self.quirk == Quirk::Shoulder {
            self.pos = owner;
            return sound;
        }
        self.decide(speed, dt);
        let pace = speed.max(MIN_PACE) * self.tempo * dt;
        self.pos = match self.act {
            Act::Walk if !self.leashed => self.follow_free(owner, spot, pace),
            Act::Walk => toward(self.pos, spot, pace),
            _ => self.pos,
        };
        self.hold(owner);
        sound
    }

    fn tick_sound(&mut self, dt: f32) -> bool {
        self.sound_in -= dt;
        if self.sound_in > 0.0 {
            return false;
        }
        self.sound_in = self.rng.randf_range(SOUND_EVERY.0, SOUND_EVERY.1) as f32;
        true
    }

    /// Timers, waiting and the kind's quirk.
    fn decide(&mut self, speed: f32, dt: f32) {
        self.rest = (self.rest - dt).max(0.0);
        self.left -= dt;
        let moving = speed >= OWNER_STILL;
        self.still = if moving { 0.0 } else { self.still + dt };
        if matches!(self.act, Act::Sniff | Act::Balk) || (self.act == Act::Stand && moving) {
            if self.left > 0.0 {
                return;
            }
            self.act = Act::Walk;
            self.rest = QUIRK_REST;
        }
        if !moving {
            self.act = if self.still > SIT_AFTER {
                Act::Sit
            } else {
                Act::Stand
            };
            return;
        }
        self.act = Act::Walk;
        if self.rest > 0.0 {
            return;
        }
        let (rate, act, time) = match self.quirk {
            Quirk::Sniffs => (SNIFF_RATE, Act::Sniff, SNIFF_TIME),
            Quirk::Dawdles => (DAWDLE_RATE, Act::Stand, DAWDLE_TIME),
            Quirk::Balks => (BALK_RATE, Act::Balk, BALK_TIME),
            Quirk::Slow | Quirk::Shoulder => return,
        };
        if self.rng.randf() < rate * dt as f64 {
            self.act = act;
            self.left = self.rng.randf_range(time.0, time.1) as f32;
        }
    }

    /// Free followers stay near; far behind they run.
    fn follow_free(&self, owner: [f32; 2], spot: [f32; 2], pace: f32) -> [f32; 2] {
        let gap = sub(owner, self.pos);
        let d = dot(gap, gap).sqrt();
        if d < FREE_NEAR {
            return self.pos;
        }
        let run = if d > FREE_FAR * 0.6 { CATCH_UP } else { 1.0 };
        toward(self.pos, spot, pace * run)
    }

    /// The leash: a taut leash drags the pet along and ends its pause; a balking donkey
    /// stretches it a little first.
    fn hold(&mut self, owner: [f32; 2]) {
        let stretch = if self.act == Act::Balk {
            BALK_STRETCH
        } else {
            1.0
        };
        let max = self.reach() * stretch;
        let rel = sub(self.pos, owner);
        if dot(rel, rel) <= max * max {
            return;
        }
        let l = norm(rel);
        let limit = if self.leashed { max } else { FREE_FAR };
        self.pos = [owner[0] + l[0] * limit, owner[1] + l[1] * limit];
        if matches!(self.act, Act::Balk | Act::Stand | Act::Sniff) && self.still == 0.0 {
            self.act = Act::Walk;
            self.rest = QUIRK_REST;
        }
    }
}

#[cfg(test)]
#[path = "pet_walk_tests.rs"]
mod tests;
