//! Measures how alive and how clumped the crowd is in the synthetic quarter
//! ([`super::crowd_testcity`]): biggest bunch of people outside queues, time spent
//! standing for no reason, squeeze-throughs, people per waiting corner and how close
//! they stand, share of passers-by heading somewhere.
//!
//! `cargo test --release measure_quarter -- --ignored --nocapture` prints the numbers.

use std::collections::HashMap;

use super::crowd::{Crowd, State};
use super::crowd_dogs;
use super::crowd_places::Pose;
use super::crowd_social::offset;
use super::crowd_testcity::{city, tick_lights};
use super::crowd_visits::{self, Stage};

/// Radius (m) of a bunch.
const BUNCH: f32 = 3.0;
/// Pace below which a walking person counts as standing.
const STILL: f64 = 0.05;

#[derive(Default, Debug)]
pub struct Metrics {
    /// Most people within [`BUNCH`] of one person outside queues (max and mean of samples).
    pub bunch_max: usize,
    pub bunch_mean: f32,
    /// Wanted groups, not counted in the bunches: longest queue, most spectators within
    /// [`BUNCH`] of one of them, most people standing in front of one venue at night.
    pub queue_max: usize,
    pub watch_max: usize,
    pub venue_max: usize,
    /// Share of person-samples standing without a reason.
    pub idle: f32,
    /// Squeeze-throughs per person and minute.
    pub squeezes: f32,
    /// People per waiting corner (mean, max) and mean distance to the nearest other
    /// waiting person at that corner (m).
    pub corner_mean: f32,
    pub corner_max: usize,
    pub corner_gap: f32,
    /// Share of passer-by samples with a place to go to (or being at it).
    pub purpose: f32,
    /// Places holding more people than they have room for (samples).
    pub overbooked: usize,
    /// Share of person-samples chatting on the sidewalk, looking at something, and
    /// waiting while the dog sniffs.
    pub chatting: f32,
    pub looking: f32,
    pub dogs: f32,
    /// What people in big bunches do ([`super::crowd_metrics_why`]).
    pub why: HashMap<String, usize>,
}

fn lead(c: &Crowd, i: usize) -> usize {
    c.walkers[i].follow.map_or(i, |(l, _)| l)
}

fn seen_at(c: &Crowd, i: usize) -> [f32; 2] {
    let o = offset(c, i);
    [c.walkers[i].pos[0] + o[0], c.walkers[i].pos[1] + o[1]]
}

/// Whether person `i` stands still for a reason one can see.
pub fn has_reason(c: &Crowd, i: usize) -> bool {
    let l = lead(c, i);
    let w = &c.walkers[l];
    w.visit.is_some()
        || super::crowd_trip::heading(c, i)
        || w.state == State::Wait
        || crowd_dogs::busy(c, l)
        || w.soc.greet_left > 0.0
        || w.soc.hold > 0.0
        || c.walkers[i].hit.holds()
        || super::crowd_chat::reason(c, l)
}

fn standing(c: &Crowd, i: usize) -> bool {
    let w = &c.walkers[lead(c, i)];
    !w.moving || w.soc.pace < STILL
}

fn queued(c: &Crowd, i: usize) -> bool {
    c.walkers[lead(c, i)]
        .visit
        .as_ref()
        .is_some_and(|v| v.stage == Stage::Line)
}

/// Watches something that happened.
fn watches(c: &Crowd, i: usize) -> bool {
    let stop = c.walkers[lead(c, i)].stop.as_ref();
    stop.is_some_and(|s| s.kind == super::crowd_chat::Kind::Gawk)
}

/// Most of the people `of` within [`BUNCH`] of one of them, and who.
fn biggest(of: &[usize], at: &[[f32; 2]]) -> Vec<usize> {
    let near = |i: usize| -> Vec<usize> {
        let close = |j: &usize| (at[i][0] - at[*j][0]).hypot(at[i][1] - at[*j][1]) <= BUNCH;
        of.iter().copied().filter(close).collect()
    };
    let all = of.iter().map(|&i| near(i));
    all.reduce(|a, b| if b.len() > a.len() { b } else { a })
        .unwrap_or_default()
}

/// Sizes of the wanted groups into `m`.
fn wanted(c: &Crowd, shown: &[usize], at: &[[f32; 2]], m: &mut Metrics) {
    let watching: Vec<usize> = shown.iter().copied().filter(|&i| watches(c, i)).collect();
    m.watch_max = m.watch_max.max(biggest(&watching, at).len());
    let mut lines: HashMap<usize, usize> = HashMap::new();
    let mut venues: HashMap<i32, usize> = HashMap::new();
    for &i in shown {
        let Some(v) = c.walkers[lead(c, i)].visit.as_ref() else {
            continue;
        };
        if v.stage == Stage::Line {
            *lines.entry(v.place).or_default() += 1;
        }
        let p = &c.places.list[v.place];
        if p.kind == super::crowd_places::Kind::PubDoor {
            *venues.entry(p.node).or_default() += 1;
        }
    }
    let most = |of: Option<usize>, before: usize| of.unwrap_or(0).max(before);
    m.queue_max = most(lines.into_values().max(), m.queue_max);
    m.venue_max = most(venues.into_values().max(), m.venue_max);
}

/// Passer-by `i` (leader, no day plan) has a place to go to.
pub fn purposeful(c: &Crowd, i: usize) -> bool {
    c.walkers[i].visit.is_some() || super::crowd_trip::heading(c, i)
}

#[derive(Default)]
struct Sums {
    samples: usize,
    bunch: usize,
    still: usize,
    idle: usize,
    corners: usize,
    waiting: usize,
    gap: f32,
    gaps: usize,
    passers: usize,
    with_goal: usize,
    chat: usize,
    look: usize,
    dog: usize,
}

/// One sample of the crowd into `s` and `m`.
fn sample(c: &Crowd, s: &mut Sums, m: &mut Metrics) {
    let n = c.walkers.len();
    let shown: Vec<usize> = (0..n)
        .filter(|&i| !c.walkers[i].parked && crowd_visits::pose(c, i).0 != Pose::Inside)
        .collect();
    let at: Vec<[f32; 2]> = (0..n).map(|i| seen_at(c, i)).collect();
    let plain = |&i: &usize| !queued(c, i) && !watches(c, i);
    let free: Vec<usize> = shown.iter().copied().filter(plain).collect();
    wanted(c, &shown, &at, m);
    let bunch = biggest(&free, &at);
    let most = bunch.len();
    super::crowd_metrics_why::explain(c, &bunch, &at, &mut m.why);
    m.bunch_max = m.bunch_max.max(most);
    s.bunch += most;
    s.samples += 1;
    for &i in &shown {
        if standing(c, i) {
            s.still += 1;
            s.idle += (!has_reason(c, i)) as usize;
        }
    }
    let mut corners: HashMap<i32, Vec<usize>> = HashMap::new();
    for &i in &shown {
        let w = &c.walkers[lead(c, i)];
        if w.state == State::Wait {
            corners.entry(w.current).or_default().push(i);
        }
    }
    for v in corners.values() {
        s.corners += 1;
        s.waiting += v.len();
        m.corner_max = m.corner_max.max(v.len());
        for &i in v {
            let near = v
                .iter()
                .filter(|&&j| j != i)
                .map(|&j| ((at[i][0] - at[j][0]).powi(2) + (at[i][1] - at[j][1]).powi(2)).sqrt())
                .fold(f32::MAX, f32::min);
            if near < f32::MAX {
                s.gap += near;
                s.gaps += 1;
            }
        }
    }
    for &i in &shown {
        let w = &c.walkers[lead(c, i)];
        if let Some(st) = w.stop.as_ref() {
            match st.kind {
                super::crowd_chat::Kind::Chat => s.chat += 1,
                super::crowd_chat::Kind::Look => s.look += 1,
                super::crowd_chat::Kind::Dog => s.dog += 1,
                _ => {}
            }
        }
        let w = &c.walkers[i];
        if w.follow.is_none() && w.resident.is_none() {
            s.passers += 1;
            s.with_goal += purposeful(c, i) as usize;
        }
    }
    for p in &c.places.list {
        let cap = super::crowd_places::rule(p.kind).cap;
        m.overbooked += (p.users > cap && cap < 255) as usize;
    }
}

/// As the game does around the player: one venue short of people gets somebody.
fn supply(c: &mut Crowd, k: usize) {
    let short = c.short_venues([0.0, 0.0], 500.0);
    if short.is_empty() {
        return;
    }
    let venue = short[k / 10 % short.len()];
    let free = |w: &super::crowd_person::Walker| w.visit.is_none() && w.stop.is_none();
    let people = c.walkers.len();
    let i = (0..people)
        .map(|j| (j + k * 7) % people)
        .find(|&j| free(&c.walkers[j]) && c.walkers[j].resident.is_none());
    if let Some(i) = i {
        c.bring_guest(i, venue, 0, true);
    }
}

/// Runs the quarter for `minutes` from `hours` (one game hour per real minute) and
/// measures every half second.
pub fn measure(people: usize, minutes: f32, hours: f32, seed: u64) -> Metrics {
    let mut c = city(people, hours, seed);
    let dt = 1.0 / 20.0;
    let steps = (minutes * 60.0 / dt as f32) as usize;
    let levels = vec![0u8; people];
    let (mut m, mut s) = (Metrics::default(), Sums::default());
    let mut was: Vec<bool> = vec![false; people];
    let mut squeezes = 0usize;
    let mut shown_samples = 0usize;
    for k in 0..steps {
        tick_lights(&mut c, dt);
        let h = hours + (k as f32 * dt as f32) / 60.0;
        c.places.set_hours(h.rem_euclid(24.0), &c.graph);
        c.step(dt, &levels);
        if k % 10 == 0 {
            supply(&mut c, k);
        }
        for (i, w) in c.walkers.iter().enumerate() {
            let now = w.soc.squeeze > 0.0;
            squeezes += (now && !was[i]) as usize;
            was[i] = now;
        }
        if k % 10 == 0 && k as f32 * dt as f32 >= 30.0 {
            shown_samples += c.walkers.iter().filter(|w| !w.parked).count();
            sample(&c, &mut s, &mut m);
        }
    }
    let f = |a: usize, b: usize| a as f32 / b.max(1) as f32;
    m.bunch_mean = f(s.bunch, s.samples);
    m.idle = f(s.idle, shown_samples);
    m.squeezes = squeezes as f32 / people as f32 / minutes;
    m.corner_mean = f(s.waiting, s.corners);
    m.corner_gap = s.gap / s.gaps.max(1) as f32;
    m.purpose = f(s.with_goal, s.passers);
    m.chatting = f(s.chat, shown_samples);
    m.looking = f(s.look, shown_samples);
    m.dogs = f(s.dog, shown_samples);
    m
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    #[ignore]
    fn measure_quarter() {
        let runs = [
            (8.0, 1),
            (16.0, 2),
            (12.0, 3),
            (21.0, 4),
            (8.0, 5),
            (16.0, 6),
            (23.0, 7),
            (21.5, 8),
            (8.0, 9),
            (12.0, 10),
            (18.0, 11),
            (0.5, 12),
            (16.0, 21),
            (12.0, 22),
            (21.0, 23),
            (8.0, 24),
            (16.0, 25),
            (12.0, 26),
            (18.0, 27),
            (23.0, 28),
        ];
        std::thread::scope(|s| {
            for (hours, seed) in runs {
                s.spawn(move || {
                    let m = measure(260, 10.0, hours, seed);
                    println!(
                        "K {hours}/{seed} max {} idle {:.4} squeeze {:.3} q {} v {} why {:?}",
                        m.bunch_max, m.idle, m.squeezes, m.queue_max, m.venue_max, m.why
                    );
                });
            }
        });
    }
}
