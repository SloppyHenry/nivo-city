//! People in the rain: umbrellas open (who has one is part of the figure, handed in by the
//! game), the others walk faster and now and then take shelter close to a house wall until
//! it eases off; benches, tables and playgrounds empty.

use super::crowd::Crowd;
use super::crowd_chat::{Kind as Aside, Phase, Stop};
use super::crowd_meet::free_here;
use super::crowd_places::{Kind, Pose};
use super::crowd_visits;
use super::street_events::dist;

/// Rain strength (0..1) from which people without an umbrella hurry, and take shelter.
pub const HURRY_FROM: f32 = 0.12;
pub const SHELTER_FROM: f32 = 0.35;
/// How much faster they walk, from and at full rain.
const RUSH: (f64, f64) = (1.25, 1.7);
/// Thinking about shelter: how often (s) and the chance each time.
const THINK: f32 = 3.0;
const CHANCE: f64 = 0.22;
/// A wall this near (m) will do; distance (m) of the body to it.
const WALL: f32 = 4.5;
const GAP: f32 = 0.45;
/// At most so many shelter within this radius (m), this far (m) apart.
const CROWD: usize = 3;
const CROWD_R: f32 = 9.0;
const APART: f32 = 0.9;
/// How long (s) they stay, and once the rain is over.
const STAY: (f64, f64) = (25.0, 70.0);
const AFTER: f32 = 3.0;
/// Whoever sits outside when it starts gets up within this time (s).
const GET_UP: f32 = 5.0;

/// Places in the open nobody seeks in the rain.
pub fn outdoors(k: Kind) -> bool {
    matches!(
        k,
        Kind::Bench
            | Kind::Table
            | Kind::Play
            | Kind::Sight
            | Kind::Fountain
            | Kind::Poster
            | Kind::Doorstep
            | Kind::PubDoor
    )
}

/// Person `i` (or whoever they walk with) has the umbrella up.
pub fn covered(c: &Crowd, i: usize) -> bool {
    c.places.rain > c.walkers[i].mood.opens_at
}

/// One step: pace and shelter of everybody computed.
pub fn step(c: &mut Crowd, dt: f32, run: &[bool]) {
    let rain = c.places.rain;
    let k = ((rain - HURRY_FROM) / (1.0 - HURRY_FROM)).clamp(0.0, 1.0) as f64;
    for (i, &go) in run.iter().enumerate().take(c.walkers.len()) {
        if !go || c.walkers[i].follow.is_some() {
            continue;
        }
        let wet = rain > HURRY_FROM && !covered(c, i);
        c.walkers[i].mood.rush = if wet {
            RUSH.0 + (RUSH.1 - RUSH.0) * k
        } else {
            1.0
        };
        if rain < HURRY_FROM {
            dry(c, i);
            continue;
        }
        get_up(c, i, rain);
        let m = &mut c.walkers[i].mood;
        m.dry_rest -= dt;
        if wet && rain > SHELTER_FROM && m.dry_rest <= 0.0 {
            m.dry_rest = THINK;
            shelter(c, i);
        }
    }
}

/// The rain is over: whoever shelters walks on soon.
fn dry(c: &mut Crowd, i: usize) {
    if let Some(s) = c.walkers[i].stop.as_mut()
        && s.kind == Aside::Shelter
    {
        s.left = s.left.min(AFTER);
    }
}

/// Passers-by sitting in the open get up; residents end it with their plan.
fn get_up(c: &mut Crowd, i: usize, rain: f32) {
    if rain < SHELTER_FROM || c.walkers[i].resident.is_some() {
        return;
    }
    if let Some(v) = c.walkers[i].visit.as_mut()
        && v.phase == crowd_visits::Phase::Stay
        && outdoors(c.places.list[v.place].kind)
    {
        v.left = v.left.min(GET_UP);
    }
}

fn shelter(c: &mut Crowd, i: usize) {
    if !free_here(c, i) || !c.walkers[i].mood.free() || c.rng.randf() >= CHANCE {
        return;
    }
    let at = c.walkers[i].pos;
    let Some((n, d)) = c.walls.nearest(at, WALL) else {
        return;
    };
    let k = GAP - d;
    let spot = c
        .walls
        .push_out([at[0] + n[0] * k, at[1] + n[1] * k], GAP * 0.9)
        .at;
    if c.places
        .roads
        .blocked(at, spot, c.walkers[i].ground_y as f32)
    {
        return;
    }
    let near: Vec<f32> = c
        .walkers
        .iter()
        .filter_map(|w| w.stop.as_ref())
        .filter(|s| s.kind == Aside::Shelter)
        .map(|s| dist(s.spot, spot))
        .collect();
    let crowd = near.iter().filter(|&&d| d < CROWD_R).count();
    if crowd >= CROWD || near.iter().any(|&d| d < APART) {
        return;
    }
    let left = c.rng.randf_range(STAY.0, STAY.1) as f32;
    c.walkers[i].stop = Some(Stop {
        kind: Aside::Shelter,
        partner: None,
        phase: Phase::Go,
        left,
        spot,
        face: n,
        back: at,
        pose: Pose::Stand,
    });
}

#[cfg(test)]
#[path = "crowd_weather_tests.rs"]
mod tests;
