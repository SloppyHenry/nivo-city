//! Daily routines: residents get a home, a workplace and a day plan (`routines.json`) and
//! walk from place to place with the pathfinder ([`super::crowd_route`]).
//!
//! Nothing refers to a particular map: plans name place kinds, and home and work are
//! picked from the places of whatever city is loaded ([`super::crowd_places`]). A kind the
//! map lacks means walking around instead. Nothing runs far from the player: whoever wakes
//! up after a while is put straight where their plan says they are by now.

use std::sync::LazyLock;

use serde::Deserialize;

use super::crowd::{Crowd, State};
use super::crowd_places::Kind;
use super::crowd_visits::{self, Phase, Stage};

/// Not run for this long (s) and the plan moved on: put the person there directly.
const SETTLE_AFTER: f32 = 20.0;
/// Close enough (m) to the sidewalk node of the place to step in.
const AT_NODE: f32 = 1.5;
/// Each resident runs their plan up to this many hours early or late.
const SHIFT: f32 = 0.5;
/// How far (m) people go for errands before distance starts to matter.
const ERRAND_RANGE: f32 = 80.0;

const WORK: [Kind; 4] = [Kind::Shop, Kind::Food, Kind::Bar, Kind::Stall];

#[derive(Deserialize)]
#[serde(untagged)]
enum DoDef {
    One(String),
    Kinds(Vec<String>),
}

#[derive(Deserialize)]
struct SlotDef {
    from: f32,
    #[serde(rename = "do")]
    act: DoDef,
}

#[derive(Deserialize)]
struct RoutineDef {
    id: String,
    weight: f32,
    day: Vec<SlotDef>,
}

#[derive(Deserialize)]
struct File {
    routines: Vec<RoutineDef>,
}

#[derive(Clone, Debug, PartialEq)]
pub enum Act {
    Home,
    Work,
    Walk,
    Kinds(Vec<Kind>),
}

pub struct Routine {
    pub id: String,
    pub weight: f32,
    /// (from hour, what), sorted by hour.
    pub day: Vec<(f32, Act)>,
}

fn kind_by_name(s: &str) -> Option<Kind> {
    Some(match s {
        "Shop" => Kind::Shop,
        "Food" => Kind::Food,
        "Bar" => Kind::Bar,
        "Club" => Kind::Club,
        "Bench" => Kind::Bench,
        "Table" => Kind::Table,
        "Stop" => Kind::Stop,
        "Poster" => Kind::Poster,
        "Bin" => Kind::Bin,
        "Fountain" => Kind::Fountain,
        "Play" => Kind::Play,
        "Stall" => Kind::Stall,
        "Snack" => Kind::Snack,
        "Sight" => Kind::Sight,
        "Home" => Kind::Home,
        _ => return None,
    })
}

/// Who goes out to eat may also pick a snack bar.
fn with_snacks(mut v: Vec<Kind>) -> Vec<Kind> {
    if v.contains(&Kind::Food) && !v.contains(&Kind::Snack) {
        v.push(Kind::Snack);
    }
    v
}

fn act(d: &DoDef) -> Act {
    match d {
        DoDef::One(s) if s == "home" => Act::Home,
        DoDef::One(s) if s == "work" => Act::Work,
        DoDef::One(s) => kind_by_name(s).map_or(Act::Walk, |k| Act::Kinds(with_snacks(vec![k]))),
        DoDef::Kinds(v) => Act::Kinds(with_snacks(
            v.iter().filter_map(|s| kind_by_name(s)).collect(),
        )),
    }
}

pub static ROUTINES: LazyLock<Vec<Routine>> = LazyLock::new(|| {
    let f: File = serde_json::from_str(include_str!("routines.json")).expect("routines.json");
    f.routines
        .into_iter()
        .map(|r| {
            let mut day: Vec<(f32, Act)> = r.day.iter().map(|s| (s.from, act(&s.act))).collect();
            day.sort_by(|a, b| a.0.total_cmp(&b.0));
            Routine {
                id: r.id,
                weight: r.weight,
                day,
            }
        })
        .collect()
});

/// A person with a home, a job and a day plan.
#[derive(Clone, Debug)]
pub struct Resident {
    pub routine: usize,
    /// Place indices, -1 if the map has none.
    pub home: i32,
    pub work: i32,
    /// Hours this person runs early (negative) or late.
    pub shift: f32,
    /// Current entry of the plan and the place it leads to (-1 = walking around).
    pub slot: usize,
    pub place: i32,
    /// Time (s) not run.
    pub idle: f32,
}

/// Entry of `r`'s plan at `hours` (the last one of the day before runs past midnight).
pub fn slot_at(r: &Routine, hours: f32) -> usize {
    r.day
        .iter()
        .rposition(|(from, _)| *from <= hours.rem_euclid(24.0))
        .unwrap_or(r.day.len().saturating_sub(1))
}

fn of_kinds(c: &Crowd, kinds: &[Kind]) -> Vec<usize> {
    (0..c.places.list.len())
        .filter(|&k| kinds.contains(&c.places.list[k].kind))
        .collect()
}

fn random_of(c: &mut Crowd, ids: &[usize]) -> i32 {
    if ids.is_empty() {
        return -1;
    }
    ids[(c.rng.randf() * ids.len() as f64) as usize % ids.len()] as i32
}

/// Home and workplace from the places of the loaded map.
pub fn assign(c: &mut Crowd, people: impl IntoIterator<Item = usize>) {
    let (homes, works) = (of_kinds(c, &[Kind::Home]), of_kinds(c, &WORK));
    for i in people {
        settle(c, i, &homes, &works);
    }
}

fn settle(c: &mut Crowd, i: usize, homes: &[usize], works: &[usize]) {
    let home = random_of(c, homes);
    let work = random_of(c, works);
    if let Some(r) = c.walkers[i].resident.as_mut() {
        r.home = home;
        r.work = work;
        r.slot = usize::MAX;
        r.idle = SETTLE_AFTER; // settle right away
    }
}

/// Turns about `share` of the people (not companions) into residents.
pub fn make_residents(c: &mut Crowd, share: f32) -> usize {
    let total: f32 = ROUTINES.iter().map(|r| r.weight).sum();
    let mut made = 0;
    for i in 0..c.walkers.len() {
        let w = &c.walkers[i];
        if w.follow.is_some() || w.resident.is_some() || c.rng.randf() as f32 >= share {
            continue;
        }
        let mut pick = c.rng.randf() as f32 * total;
        let routine = ROUTINES
            .iter()
            .position(|r| {
                pick -= r.weight;
                pick <= 0.0
            })
            .unwrap_or(0);
        let shift = (c.rng.randf() as f32 * 2.0 - 1.0) * SHIFT;
        c.walkers[i].resident = Some(Resident {
            routine,
            home: -1,
            work: -1,
            shift,
            slot: usize::MAX,
            place: -1,
            idle: 0.0,
        });
        assign(c, [i]);
        made += 1;
    }
    made
}

/// The place for `what`: home and work fixed, errands near and busy ones more likely.
fn place_for(c: &mut Crowd, i: usize, what: &Act) -> i32 {
    let r = c.walkers[i].resident.as_ref().unwrap();
    match what {
        Act::Home => r.home,
        Act::Work => r.work,
        Act::Walk => -1,
        Act::Kinds(kinds) => {
            let at = c.walkers[i].pos;
            let opts: Vec<(usize, f32)> = (0..c.places.list.len())
                .filter_map(|k| {
                    let p = &c.places.list[k];
                    if !kinds.contains(&p.kind) || !c.places.room(k) {
                        return None; // full, counting those already on their way
                    }
                    let d = ((p.spot[0] - at[0]).powi(2) + (p.spot[1] - at[1]).powi(2)).sqrt();
                    Some((k, c.places.weight(k).max(0.1) / (1.0 + d / ERRAND_RANGE)))
                })
                .collect();
            let total: f32 = opts.iter().map(|o| o.1).sum();
            if total <= 0.0 {
                return -1;
            }
            let mut pick = c.rng.randf() as f32 * total;
            let k = opts
                .iter()
                .find(|o| {
                    pick -= o.1;
                    pick <= 0.0
                })
                .map_or(opts[0].0, |o| o.0);
            // Counts at once: the next one deciding this frame sees it taken.
            if let Some(n) = c.places.coming.get_mut(k) {
                *n = n.saturating_add(1);
            }
            k as i32
        }
    }
}

/// Who is on a visit to some other place than the plan says leaves it now.
fn leave_other(c: &mut Crowd, i: usize, place: i32) {
    let Some(v) = c.walkers[i].visit.as_mut() else {
        return;
    };
    if v.place as i32 == place || v.phase == Phase::Back {
        return;
    }
    let venue = matches!(c.places.list[v.place].kind, Kind::Bar | Kind::Club);
    if venue && v.phase == Phase::Stay && v.stage == Stage::Plain {
        v.left = v.left.min(0.1); // looks outside first ([`super::crowd_night`])
    } else {
        crowd_visits::leave(c, i);
    }
}

/// Steps into place `k` (visit without an end; the plan ends it). A full place: another
/// of the same kind with room, or walking around until the next entry of the plan.
fn enter(c: &mut Crowd, i: usize, k: usize, settle: bool) {
    crowd_visits::cancel(c, i);
    let r = c.walkers[i].resident.as_ref().unwrap();
    let fixed = k as i32 == r.home || k as i32 == r.work;
    if !crowd_visits::book(c, i, k, fixed) {
        let other = place_for(c, i, &Act::Kinds(vec![c.places.list[k].kind]));
        c.walkers[i].resident.as_mut().unwrap().place = other;
        let w = &mut c.walkers[i];
        w.goal = if other >= 0 {
            c.places.list[other as usize].node
        } else {
            -1
        };
        w.route.clear();
        return;
    }
    if settle {
        crowd_visits::leave_line(c, i);
    }
    let w = &mut c.walkers[i];
    if let Some(v) = w.visit.as_mut() {
        v.left = f32::INFINITY;
        if settle {
            v.phase = Phase::Stay;
            w.pos = v.spot;
            w.moving = false;
            w.heading = c.places.list[k].face;
        }
    }
}

/// One step of all residents: follow the plan, walk to the place, stay until the next entry.
pub fn step(c: &mut Crowd, dt: f32, run: &[bool]) {
    let hours = c.places.hours;
    for i in 0..c.walkers.len() {
        if c.walkers[i].follow.is_some() {
            continue;
        }
        let Some(r) = c.walkers[i].resident.as_mut() else {
            continue;
        };
        if !run.get(i).copied().unwrap_or(true) {
            r.idle += dt;
            continue;
        }
        let plan = &ROUTINES[r.routine.min(ROUTINES.len() - 1)];
        let slot = slot_at(plan, hours - r.shift);
        let settle = r.idle >= SETTLE_AFTER;
        r.idle = 0.0;
        if slot != r.slot {
            r.slot = slot;
            let what = plan.day[slot].1.clone();
            let place = place_for(c, i, &what);
            c.walkers[i].resident.as_mut().unwrap().place = place;
            let busy = matches!(c.walkers[i].state, State::Cross | State::Wait);
            if settle && place >= 0 && !busy {
                let node = c.places.list[place as usize].node;
                if c.reset(i, node) {
                    enter(c, i, place as usize, true);
                    continue;
                }
            }
            leave_other(c, i, place);
            let w = &mut c.walkers[i];
            w.goal = if place >= 0 {
                c.places.list[place as usize].node
            } else {
                -1
            };
            w.route.clear();
        }
        // On the way: step in once at the sidewalk node of the place.
        let w = &c.walkers[i];
        let place = w.resident.as_ref().unwrap().place;
        if place < 0 || w.visit.is_some() || w.stop.is_some() || w.state != State::Walk {
            continue;
        }
        let n = c.graph.nodes[c.places.list[place as usize].node as usize];
        let d = ((n[0] - w.pos[0]).powi(2) + (n[1] - w.pos[1]).powi(2)).sqrt();
        if d <= AT_NODE {
            enter(c, i, place as usize, false);
        }
    }
}

/// Residents following a plan right now don't stop by places on a whim.
pub fn on_plan(c: &Crowd, i: usize) -> bool {
    c.walkers[i].resident.as_ref().is_some_and(|r| r.place >= 0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn routines_load_and_cover_the_day() {
        assert!(ROUTINES.len() >= 3);
        for r in ROUTINES.iter() {
            assert!(!r.day.is_empty(), "{}", r.id);
            assert!(r.day.windows(2).all(|w| w[0].0 <= w[1].0));
            for (_, a) in &r.day {
                if let Act::Kinds(k) = a {
                    assert!(!k.is_empty(), "unknown kind in {}", r.id);
                }
            }
        }
    }

    #[test]
    fn slot_wraps_past_midnight() {
        let w = ROUTINES.iter().find(|r| r.id == "worker").unwrap();
        assert_eq!(w.day[slot_at(w, 9.0)].1, Act::Work);
        assert_eq!(w.day[slot_at(w, 23.0)].1, Act::Home);
        assert_eq!(w.day[slot_at(w, 2.0)].1, Act::Home); // last entry of the day before
        assert_eq!(w.day[slot_at(w, 26.0)].1, Act::Home);
    }

    /// A worker on a street with a home at one end and a shop at the other: at home in
    /// the morning, walks to work, walks home in the evening. Map-free: only model names.
    #[test]
    fn worker_lives_the_day_on_any_map() {
        use super::super::crowd::Graph;
        use super::super::crowd_places::Places;
        use super::super::crowd_visits::places;
        use super::super::rng::GodotRng;
        let graph = Graph {
            nodes: (0..6).map(|k| [0.0, k as f32 * 20.0]).collect(),
            neighbors: (0..6)
                .map(|k: i32| {
                    [k - 1, k + 1]
                        .into_iter()
                        .filter(|n| (0..6).contains(n))
                        .collect()
                })
                .collect(),
            crossings: Default::default(),
            sidewalk_y: 0.0,
        };
        let list = places(
            &[
                "irgendwo/kleines_wohnhaus".into(),
                "irgendwo/eckladen".into(),
            ],
            &[5.0, 0.0, 0.0, 0.0, 5.0, 100.0, 0.0, 0.0],
            &graph,
        );
        assert_eq!(list[0].kind, Kind::Home);
        assert_eq!(list[1].kind, Kind::Shop);
        let mut c = Crowd::new(graph, GodotRng::new(7));
        c.places = Places::new(list, &c.graph, 7.0);
        c.add(0, 1.4, 2);
        assert_eq!(make_residents(&mut c, 1.0), 1);
        let worker = ROUTINES.iter().position(|r| r.id == "worker").unwrap();
        let r = c.walkers[0].resident.as_mut().unwrap();
        (r.routine, r.shift) = (worker, 0.0);
        assert_eq!((r.home, r.work), (0, 1));
        let at = |c: &Crowd| {
            c.walkers[0]
                .visit
                .as_ref()
                .filter(|v| v.phase == Phase::Stay)
                .map(|v| v.place)
        };
        c.step(0.1, &[0]);
        assert_eq!(at(&c), Some(0), "settled at home in the morning");
        for (hours, want) in [(9.0, 1), (22.0, 0)] {
            c.places.set_hours(hours, &c.graph);
            let mut there = false;
            for _ in 0..60 * 200 {
                c.step(1.0 / 60.0, &[0]);
                if at(&c) == Some(want) {
                    there = true;
                    break;
                }
            }
            assert!(there, "not at place {want} by {hours}h");
        }
    }
}
