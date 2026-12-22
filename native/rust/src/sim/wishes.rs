//! Small jobs for players out of what happens in the street ([`super::street_events`]):
//! stand with the busker, help with a broken-down car, calm a quarrel, bring back a dog,
//! drive somebody. The host tells who the players are and where ([`Wishes::set_players`]),
//! this follows the jobs and says what came of them ([`Outcome`]); the server only books it.

use super::crowd::Crowd;
use super::lost_dog;
use super::passengers::{self, STANDS};
use super::street_events::{Event, Kind, dist};
use super::wish_texts as texts;
use super::wish_types::terms;
pub use super::wish_types::{DRIVING, Goal, Job, ON_FOOT, Outcome, Player, State};

#[derive(Default, Clone, Debug)]
pub struct Wishes {
    pub players: Vec<Player>,
    pub jobs: Vec<Job>,
    pub out: Vec<Outcome>,
}

/// Faster (m/s) is a jump, not driving; share of a new report in the speed.
const JUMP: f32 = 90.0;
const SMOOTH: f32 = 0.4;
/// Near enough (m) to a scene to help, and how long (s) it takes.
const HELP_NEAR: f32 = 7.0;
/// Pay: base plus per metre driven; a missed bus pays this much more.
const FARE: (f32, f32) = (8.0, 0.06);
const HURRY_PAY: f32 = 1.6;
/// Time for a ride in a hurry: from (s), plus per metre as the crow flies.
const HURRY: (f32, f32) = (30.0, 0.17);
/// Arrived within this distance (m) of the place.
const ARRIVED: f32 = 24.0;
/// Without the player's car this long (s) the passenger gets out.
const PATIENCE: f32 = 10.0;

impl Wishes {
    /// Players in the street now: id, place, mode; `dt` s since the last report.
    pub fn set_players(&mut self, now: Vec<(String, [f32; 2], u8)>, dt: f32) {
        let old = std::mem::take(&mut self.players);
        self.players = now
            .into_iter()
            .map(|(id, at, mode)| {
                let was = old.iter().find(|p| p.id == id);
                // Smoothed: reports from the network come in lumps; jumps don't count.
                let now = was.map_or(0.0, |p| dist(p.at, at) / dt.max(0.05));
                let last = was.map_or(0.0, |p| p.speed);
                let speed = if now > JUMP {
                    last
                } else {
                    last + (now - last) * SMOOTH
                };
                Player {
                    speeding: was.map(|p| p.speeding.clone()).unwrap_or_default(),
                    id,
                    at,
                    speed,
                    mode,
                }
            })
            .collect();
    }

    pub fn player(&self, id: &str) -> Option<&Player> {
        self.players.iter().find(|p| p.id == id)
    }

    /// Where player `id` walks; `None` if they don't.
    pub fn walker(&self, id: &str) -> Option<(String, [f32; 2])> {
        let p = self.player(id).filter(|p| p.mode == ON_FOOT)?;
        Some((p.id.clone(), p.at))
    }

    fn nearest(
        &self,
        at: [f32; 2],
        r: f32,
        fits: impl Fn(&Player) -> bool,
    ) -> Option<(String, f32)> {
        self.players
            .iter()
            .filter(|p| fits(p))
            .map(|p| (p.id.clone(), dist(p.at, at)))
            .filter(|&(_, d)| d <= r)
            .min_by(|a, b| a.1.total_cmp(&b.1))
    }

    /// The nearest player on foot within `r` m of `at`, and how far.
    pub fn on_foot(&self, at: [f32; 2], r: f32) -> Option<(String, f32)> {
        self.nearest(at, r, |p| p.mode == ON_FOOT)
    }

    /// A player whose car stands (slower than `slow` m/s) within `r` m of `at` without a
    /// passenger.
    pub fn car_at(&self, at: [f32; 2], r: f32, slow: f32) -> Option<String> {
        let taken = |id: &str| {
            let ride = |j: &Job| matches!(j.goal, Goal::Ride { .. });
            self.jobs.iter().any(|j| ride(j) && j.player == id)
        };
        self.nearest(at, r, |p| {
            p.mode == DRIVING && p.speed < slow && !taken(&p.id)
        })
        .map(|(id, _)| id)
    }
}

fn say(c: &mut Crowd, j: &Job, state: State, pay: i64, text: String, to: Option<[f32; 2]>) {
    let (_, _, regard, standing) = terms(j.kind);
    let done = state == State::Done;
    c.wishes.out.push(Outcome {
        player: j.player.clone(),
        person: j.person,
        kind: texts::name(j.kind),
        state,
        money: if done { pay } else { 0 },
        regard: if done { regard } else { 0 },
        standing: if done { standing } else { 0 },
        cred: 0,
        text,
        to,
    });
}

/// Player `id` talks to person `i`: what they ask for, if they take part in an event; the
/// job counts as taken.
pub fn ask(c: &mut Crowd, id: &str, i: usize) -> Option<String> {
    let e = c.events.list.iter().find(|e| e.cast.contains(&i))?.clone();
    let text = texts::ask(c, &e, i);
    if e.kind.ride()
        || c.wishes
            .jobs
            .iter()
            .any(|j| j.event == e.id && j.player == id)
    {
        return Some(text);
    }
    let job = scene_job(c, &e, id);
    let to = e.dog.as_ref().map(|d| d.bound_for()).or(e.car);
    say(c, &job, State::Taken, 0, text.clone(), to);
    c.wishes.jobs.push(job);
    Some(text)
}

fn scene_job(c: &Crowd, e: &Event, id: &str) -> Job {
    let (stay, pay, ..) = terms(e.kind);
    Job {
        player: id.into(),
        event: e.id,
        kind: e.kind,
        person: c.walkers[e.cast[0]].id,
        goal: if e.kind == Kind::LostDog {
            Goal::Dog
        } else {
            Goal::Stay(stay)
        },
        time: 0.0,
        limit: f32::INFINITY,
        lost: 0.0,
        pay,
    }
}

/// The dog of event `e` is back thanks to player `id` (asked for or not).
pub fn dog_home(c: &mut Crowd, e: &Event, id: &str) {
    let job = scene_job(c, e, id);
    c.wishes.jobs.retain(|j| j.event != e.id || j.player != id);
    say(
        c,
        &job,
        State::Done,
        job.pay,
        texts::done(Kind::LostDog),
        None,
    );
}

/// Player `id` takes person `i` along to `place`.
pub fn ride(c: &mut Crowd, id: &str, i: usize, place: usize, hurry: bool) {
    let to = c.places.list[place].spot;
    let way = dist(to, c.walkers[i].pos);
    let kind = if hurry {
        Kind::MissedBus
    } else {
        Kind::Passenger
    };
    let more = if hurry { HURRY_PAY } else { 1.0 };
    let job = Job {
        player: id.into(),
        event: 0,
        kind,
        person: c.walkers[i].id,
        goal: Goal::Ride { person: i, place },
        time: 0.0,
        limit: if hurry {
            HURRY.0 + HURRY.1 * way
        } else {
            f32::INFINITY
        },
        lost: 0.0,
        pay: ((FARE.0 + FARE.1 * way) * more).round() as i64,
    };
    let text = texts::ride(c, i, place, job.limit);
    say(c, &job, State::Taken, 0, text, Some(to));
    c.wishes.jobs.push(job);
}

/// One step of all jobs.
pub fn step(c: &mut Crowd, dt: f32) {
    let jobs = std::mem::take(&mut c.wishes.jobs);
    let mut open = Vec::new();
    for mut j in jobs {
        j.time += dt;
        let going = match j.goal {
            Goal::Ride { person, place } => drive(c, &mut j, person, place, dt),
            _ => help(c, &mut j, dt),
        };
        if going {
            open.push(j);
        }
    }
    // `ask` cannot run in between, so nothing was added meanwhile.
    c.wishes.jobs = open;
}

/// A job at a scene; false once it is over.
fn help(c: &mut Crowd, j: &mut Job, dt: f32) -> bool {
    let Some(k) = c.events.list.iter().position(|e| e.id == j.event) else {
        say(c, j, State::Failed, 0, texts::over(j.kind), None);
        return false;
    };
    let e = &c.events.list[k];
    let near = c.wishes.walker(&j.player).is_some_and(|(_, at)| {
        dist(at, e.at) < HELP_NEAR || e.car.is_some_and(|p| dist(at, p) < HELP_NEAR)
    });
    if let Goal::Stay(left) = &mut j.goal {
        if near {
            *left -= dt;
        }
        if *left <= 0.0 {
            // Helped: the car starts again, the two calm down; the busker plays on.
            if j.kind != Kind::Busker {
                c.events.list[k].left = c.events.list[k].left.min(1.5);
            }
            say(c, j, State::Done, j.pay, texts::done(j.kind), None);
            return false;
        }
    }
    true
}

/// A ride; false once the passenger has got out.
fn drive(c: &mut Crowd, j: &mut Job, person: usize, place: usize, dt: f32) -> bool {
    let car = c.wishes.player(&j.player).filter(|p| p.mode == DRIVING);
    let Some((at, speed)) = car.map(|p| (p.at, p.speed)) else {
        j.lost += dt;
        if j.lost < PATIENCE {
            return true;
        }
        let at = c.walkers[person].pos;
        passengers::get_out(c, person, at, place);
        say(c, j, State::Failed, 0, texts::over(j.kind), None);
        return false;
    };
    j.lost = 0.0;
    c.walkers[person].pos = at;
    let to = c.places.list.get(place).map_or(at, |p| p.spot);
    if dist(at, to) > ARRIVED || speed > STANDS {
        return true;
    }
    passengers::get_out(c, person, at, place);
    let late = j.time > j.limit;
    let pay = if late { j.pay / 2 } else { j.pay };
    say(c, j, State::Done, pay, texts::arrived(late), None);
    false
}

/// New places (map changed): rides end where they are.
pub fn drop_rides(c: &mut Crowd) {
    for j in std::mem::take(&mut c.wishes.jobs) {
        if let Goal::Ride { person, .. } = j.goal {
            let at = c.walkers[person].pos;
            passengers::get_out(c, person, at, usize::MAX);
        }
    }
    for e in std::mem::take(&mut c.events.list) {
        lost_dog::home(c, e.cast.first().copied());
        e.cast
            .iter()
            .for_each(|&i| super::street_cast::release(c, i));
    }
}

#[cfg(test)]
#[path = "wishes_tests.rs"]
mod tests;
