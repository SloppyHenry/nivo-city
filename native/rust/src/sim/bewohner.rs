//! Residents one gets to know ([`super::crowd_routine::Resident`]): a lasting identity from
//! the id (name from [`crate::namen`], character from [`super::crowd_traits`]), home and
//! workplace, what they are up to by their day plan. How they meet a player depends on that
//! player's relationship with them (section `beziehungen`, `leben/beziehung.rs`): friends
//! greet, enemies shake a fist or keep out of the way. Accidents change it ([`judge`]).

use std::collections::HashMap;

use super::crowd::Crowd;
use super::crowd_places::Kind;
use super::crowd_react::Act;
use super::crowd_routine::{Act as Plan, ROUTINES, slot_at};
use super::crowd_social::GREET_TIME;
use super::stimulus::Cause;

/// Contact id of resident `id`.
pub fn key(id: i64) -> String {
    format!("bew:{id}")
}

/// Resident id of a contact id; `None` for anything else.
pub fn id_of(key: &str) -> Option<i64> {
    key.strip_prefix("bew:")?
        .parse()
        .ok()
        .filter(|&n: &i64| n >= 0)
}

/// Walker index of contact id `key` (`bew:<id>`); `None` if unknown or parked.
pub fn index_of(c: &Crowd, key: &str) -> Option<usize> {
    let id = id_of(key)?;
    c.walkers.iter().position(|w| w.id == id && !w.parked)
}

/// Name of resident `id` (the same everywhere, nothing stored).
pub fn name(id: i64) -> String {
    crate::namen::person(&key(id), 0)
}

/// What resident `i` is up to by their plan, as a German sentence part.
pub fn doing(c: &Crowd, i: usize) -> String {
    let Some(r) = c.walkers[i].resident.as_ref() else {
        return "bummelt ein bisschen herum".into();
    };
    let plan = &ROUTINES[r.routine.min(ROUTINES.len() - 1)];
    let at_place = c.walkers[i].visit.is_some();
    let what = &plan.day[slot_at(plan, c.places.hours - r.shift)].1;
    let text = match (what, at_place) {
        (Plan::Home, false) => "ist auf dem Weg nach Hause",
        (Plan::Home, true) => "ist gerade zu Hause",
        (Plan::Work, false) => "ist auf dem Weg zur Arbeit",
        (Plan::Work, true) => "ist bei der Arbeit",
        (Plan::Walk, _) => "macht einen Spaziergang",
        (Plan::Kinds(k), _) => match k.first() {
            Some(Kind::Shop | Kind::Stall) => "will noch einkaufen",
            Some(Kind::Food | Kind::Snack | Kind::Table) => "geht etwas essen",
            Some(Kind::Bar) => "geht in die Kneipe",
            Some(Kind::Club) => "geht tanzen",
            Some(Kind::Bench | Kind::Fountain | Kind::Sight) => "will sich draußen hinsetzen",
            Some(Kind::Stop) => "will den Bus nehmen",
            _ => "hat noch Besorgungen",
        },
    };
    text.into()
}

/// A resident's card: key, name, what they do, home and work spot (xz, or none), tempo.
pub fn card(c: &Crowd, i: usize) -> serde_json::Value {
    let w = &c.walkers[i];
    let spot = |k: i32| {
        (k >= 0)
            .then(|| c.places.list.get(k as usize).map(|p| p.spot))
            .flatten()
    };
    let r = w.resident.as_ref();
    let t = super::crowd_traits::of(w.id);
    serde_json::json!({
        "schluessel": key(w.id),
        "name": name(w.id),
        "tut": doing(c, i),
        "pos": w.pos,
        "wohnt": r.and_then(|r| spot(r.home)),
        "arbeitet": r.and_then(|r| spot(r.work)),
        "eilig": t.hurried(),
        "gesellig": t.social > 0.6,
    })
}

/// Nearest resident (leading themselves, not lying, visible) within `r` m of `at`.
pub fn nearest(c: &Crowd, at: [f32; 2], r: f32) -> Option<usize> {
    (0..c.walkers.len())
        .filter(|&i| {
            let w = &c.walkers[i];
            w.resident.is_some() && !w.parked && !w.hit.holds() && w.follow.is_none()
        })
        .map(|i| {
            (
                i,
                (c.walkers[i].pos[0] - at[0]).hypot(c.walkers[i].pos[1] - at[1]),
            )
        })
        .filter(|&(_, d)| d <= r)
        .min_by(|a, b| a.1.total_cmp(&b.1))
        .map(|(i, _)| i)
}

/// Players on the street and their relationships (resident id → -100..100).
#[derive(Default, Clone, Debug)]
pub struct Regards {
    pub players: Vec<([f32; 2], HashMap<i64, i32>)>,
    /// Changes since last asked: (player index in `players`, resident id) → amount.
    pub changes: HashMap<(usize, i64), i32>,
    /// Events of [`super::crowd_senses::Senses::log`] already judged.
    pub judged: usize,
}

/// Greeting, warning look or fleeing within this distance (m) of a player.
const MEET: f32 = 6.0;
const FLEE: f32 = 3.5;
/// Relationship at which residents greet, keep away, flee.
const FRIEND: i32 = 30;
const COOL: i32 = -25;
const ENEMY: i32 = -60;
/// Events kept for the game at most.
const LOG_KEEP: usize = 64;
/// A player this close to an accident (m) is held responsible.
const BLAME: f32 = 12.0;

/// Residents near a player act on their relationship with them (once per encounter).
pub fn meet(c: &mut Crowd) {
    let players = std::mem::take(&mut c.regards.players);
    for (k, (at, map)) in players.iter().enumerate() {
        for i in 0..c.walkers.len() {
            let w = &c.walkers[i];
            let Some(&value) = map.get(&w.id) else {
                continue;
            };
            let d = (w.pos[0] - at[0]).hypot(w.pos[1] - at[1]);
            let tag = -2 - k as i64; // -1 is "nobody" in last_met
            let busy = w.hit.holds() || w.parked || !w.mood.free();
            if d > MEET || w.soc.last_met == tag || busy {
                continue;
            }
            let face = [
                (at[0] - w.pos[0]) / d.max(0.01),
                (at[1] - w.pos[1]) / d.max(0.01),
            ];
            let w = &mut c.walkers[i];
            w.soc.last_met = tag;
            if value >= FRIEND {
                w.soc.greet_left = GREET_TIME;
                w.soc.greet_dir = face;
                w.react.act = Act::Look;
            } else if value <= ENEMY && d < FLEE && w.stop.is_none() {
                w.react.act = Act::Flee;
                let to = [w.pos[0] - face[0] * 5.0, w.pos[1] - face[1] * 5.0];
                super::crowd_react::run_off(c, i, to);
                continue;
            } else if value <= COOL {
                w.react.act = Act::Shout;
            } else {
                continue;
            }
            let w = &mut c.walkers[i];
            w.react.face = face;
            w.react.left = 2.5;
        }
    }
    c.regards.players = players;
}

/// What the driving player's accidents do to residents: the one knocked out or nearly hit
/// most, residents who saw it a little.
pub fn judge(c: &mut Crowd) {
    let log = &mut c.senses.log;
    let fresh: Vec<_> = log
        .iter()
        .skip(c.regards.judged.min(log.len()))
        .copied()
        .collect();
    // Nobody asks for the events (tests, server without a driver): keep only the last ones.
    let over = log.len().saturating_sub(LOG_KEEP);
    log.drain(..over);
    c.regards.judged = log.len();
    for (cause, at, person) in fresh {
        let (own, seen, reach) = match cause {
            Cause::KnockOut => (-30, -5, 15.0),
            Cause::NearMiss => (-10, -2, 8.0),
            Cause::OnSidewalk => (0, -3, 10.0),
            _ => continue,
        };
        // The player nearest to the event within reach caused it; none near: nobody to blame.
        let Some(k) = nearest_player(&c.regards.players, at, BLAME) else {
            continue;
        };
        for w in c.walkers.iter().filter(|w| w.resident.is_some()) {
            let d = (w.pos[0] - at[0]).hypot(w.pos[1] - at[1]);
            let amount = if w.id == person {
                own
            } else if d < reach {
                seen
            } else {
                0
            };
            if amount != 0 {
                *c.regards.changes.entry((k, w.id)).or_default() += amount;
            }
        }
    }
}

/// Index of the player nearest to `at` within `r` m.
fn nearest_player(
    players: &[([f32; 2], HashMap<i64, i32>)],
    at: [f32; 2],
    r: f32,
) -> Option<usize> {
    players
        .iter()
        .enumerate()
        .map(|(k, (p, _))| (k, (p[0] - at[0]).hypot(p[1] - at[1])))
        .filter(|&(_, d)| d <= r)
        .min_by(|a, b| a.1.total_cmp(&b.1))
        .map(|(k, _)| k)
}

/// Pins resident `id` to the home and work places nearest to the stored spots (within
/// 3 m), so a resident keeps their address over sessions; false if not a resident.
pub fn pin(c: &mut Crowd, id: i64, home: Option<[f32; 2]>, work: Option<[f32; 2]>) -> bool {
    let near = |c: &Crowd, p: [f32; 2]| {
        c.places
            .list
            .iter()
            .position(|q| (q.spot[0] - p[0]).hypot(q.spot[1] - p[1]) < 3.0)
            .map_or(-1, |k| k as i32)
    };
    let (h, wk) = (
        home.map_or(-1, |p| near(c, p)),
        work.map_or(-1, |p| near(c, p)),
    );
    let Some(r) = c
        .walkers
        .iter_mut()
        .find(|w| w.id == id)
        .and_then(|w| w.resident.as_mut())
    else {
        return false;
    };
    if h >= 0 {
        r.home = h;
    }
    if wk >= 0 {
        r.work = wk;
    }
    true
}

#[cfg(test)]
#[path = "bewohner_tests.rs"]
mod tests;
