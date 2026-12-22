//! Scenes in the test quarter: an accident draws a few gawkers who leave again, a car on
//! the sidewalk makes people run off, hurried people never stop.

use super::super::crowd_testcity::{city, tick_lights};
use super::super::stimulus::Cause;
use super::*;

fn run(c: &mut Crowd, secs: f32) {
    let dt = 0.05;
    let levels = vec![0u8; c.walkers.len()];
    for _ in 0..(secs / dt as f32) as usize {
        tick_lights(c, dt);
        c.step(dt, &levels);
    }
}

/// Spot near the most people (a busy sidewalk node).
fn busy_spot(c: &Crowd) -> [f32; 2] {
    let count = |p: [f32; 2]| {
        c.walkers
            .iter()
            .filter(|w| (w.pos[0] - p[0]).hypot(w.pos[1] - p[1]) < 15.0)
            .count()
    };
    *c.graph.nodes.iter().max_by_key(|&&p| count(p)).unwrap()
}

fn gawking(c: &Crowd) -> Vec<usize> {
    (0..c.walkers.len())
        .filter(|&i| matches!(c.walkers[i].react.act, Act::Gawk | Act::Film))
        .collect()
}

#[test]
fn accident_draws_a_few_gawkers_who_leave_again() {
    let mut c = city(260, 12.0, 3);
    run(&mut c, 20.0);
    let at = busy_spot(&c);
    let id = c.senses.stimuli.add(Cause::KnockOut, at, 1.0, 0);
    run(&mut c, 0.2);
    let first = gawking(&c);
    assert!(!first.is_empty(), "nobody gawks");
    assert!(first.len() <= GAWK_MAX, "{} gawkers", first.len());
    assert!(
        first
            .iter()
            .all(|&i| !crowd_traits::of(c.walkers[i].id).hurried())
    );
    run(&mut c, 8.0);
    let stand: Vec<[f32; 2]> = gawking(&c)
        .iter()
        .filter(|&&i| {
            c.walkers[i]
                .stop
                .as_ref()
                .is_some_and(|s| s.phase == Phase::Stay)
        })
        .map(|&i| c.walkers[i].pos)
        .collect();
    for (k, a) in stand.iter().enumerate() {
        let d = (a[0] - at[0]).hypot(a[1] - at[1]);
        assert!(d >= GAWK_RING - 0.5, "too close to the scene: {d}");
        for b in &stand[k + 1..] {
            assert!(
                (a[0] - b[0]).hypot(a[1] - b[1]) > 0.5,
                "gawkers on top of each other"
            );
        }
    }
    run(&mut c, 30.0);
    assert!(c.senses.stimuli.get(id).is_none(), "event still on");
    assert!(
        gawking(&c).is_empty(),
        "gawkers stay: {}",
        gawking(&c).len()
    );
}

#[test]
fn car_on_the_sidewalk_makes_people_run_off() {
    let mut c = city(260, 12.0, 4);
    run(&mut c, 10.0);
    let i = (0..c.walkers.len())
        .find(|&i| {
            let w = &c.walkers[i];
            w.follow.is_none() && w.stop.is_none() && w.visit.is_none() && w.state == State::Walk
        })
        .unwrap();
    let p = c.walkers[i].pos;
    let at = [p[0] + 2.0, p[1]];
    c.senses.stimuli.add(Cause::OnSidewalk, at, 1.0, 0);
    run(&mut c, 0.1);
    let act = c.walkers[i].react.act;
    assert!(matches!(act, Act::Flee | Act::Startle), "{act:?}");
    if act == Act::Flee {
        run(&mut c, 1.5);
        let q = c.walkers[i].pos;
        assert!((q[0] - at[0]).hypot(q[1] - at[1]) > 4.0, "did not get away");
    }
}

#[test]
fn horn_only_turns_heads() {
    let mut c = city(120, 12.0, 5);
    run(&mut c, 10.0);
    let at = busy_spot(&c);
    c.senses.stimuli.add(Cause::Horn, at, 1.0, 0);
    run(&mut c, 0.1);
    let looks = c
        .walkers
        .iter()
        .filter(|w| w.react.act == Act::Look)
        .count();
    assert!(looks > 0, "nobody looks");
    assert!(gawking(&c).is_empty(), "a horn is nothing to gawk at");
    run(&mut c, 4.0);
    assert!(
        c.walkers
            .iter()
            .all(|w| w.react.act == Act::None || w.react.seen != 1)
    );
}
