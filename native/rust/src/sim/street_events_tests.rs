//! Scenes in the test quarter: events start rarely and by the hour, keep apart, listeners
//! gather around a busker.

use super::super::crowd_testcity::{city, tick_lights};
use super::*;

fn run(c: &mut Crowd, secs: f32) {
    let dt = 0.05;
    let levels = vec![0u8; c.walkers.len()];
    for _ in 0..(secs / dt) as usize {
        tick_lights(c, dt as f64);
        c.step(dt as f64, &levels);
    }
}

fn centre(c: &Crowd) -> [f32; 2] {
    let n = c.graph.nodes.len() as f32;
    c.graph
        .nodes
        .iter()
        .fold([0.0; 2], |a, p| [a[0] + p[0] / n, a[1] + p[1] / n])
}

#[test]
fn no_players_no_events() {
    let mut c = city(120, 14.0, 3);
    run(&mut c, 60.0);
    assert!(c.events.list.is_empty() && c.events.outbox.is_empty());
}

/// With about every fourth seed ten minutes see only one kind of event; not with this one.
const SEED: u64 = 6;

#[test]
fn events_stay_within_budget_and_apart_and_follow_the_hour() {
    let mut c = city(200, 14.0, SEED);
    let mid = centre(&c);
    c.regards.players = vec![(mid, Default::default())];
    let mut asked = 0;
    let mut seen = std::collections::HashSet::new();
    for _ in 0..40 {
        run(&mut c, 15.0);
        c.regards.players = vec![(mid, Default::default())];
        // The traffic answers: there is a car for every breakdown and quarrel.
        for (id, _, at, left) in std::mem::take(&mut c.events.outbox) {
            asked += 1;
            if left > 0.0 {
                car_found(&mut c, id, Some([at[0] + 4.0, at[1]]));
            }
        }
        let list: Vec<&Event> = c.events.list.iter().filter(|e| !e.kind.ride()).collect();
        assert!(list.len() <= BUDGET, "{} scenes", list.len());
        for (i, a) in list.iter().enumerate() {
            seen.insert(a.kind.code());
            for b in &list[i + 1..] {
                assert!(dist(a.at, b.at) >= APART, "events too close");
            }
        }
    }
    assert!(seen.len() >= 2, "only {seen:?} in 10 minutes");
    assert!(asked > 0, "no car involved");
}

#[test]
fn busker_only_by_day_and_draws_listeners() {
    let mut night = city(200, 3.0, 5);
    let mid = centre(&night);
    night.regards.players = vec![(mid, Default::default())];
    for _ in 0..40 {
        run(&mut night, 15.0);
        night.regards.players = vec![(mid, Default::default())];
        assert!(night.events.list.iter().all(|e| e.kind != Kind::Busker));
    }
    let mut c = city(260, 14.0, 7);
    let mid = centre(&c);
    c.regards.players = vec![(mid, Default::default())];
    let mut listeners = 0;
    for _ in 0..80 {
        run(&mut c, 15.0);
        c.regards.players = vec![(mid, Default::default())];
        if let Some(e) = c.events.list.iter().find(|e| e.kind == Kind::Busker) {
            let near = c
                .walkers
                .iter()
                .filter(|w| dist(w.pos, e.at) < 12.0 && w.stop.is_some())
                .count();
            listeners = listeners.max(near);
        }
    }
    assert!(listeners >= 1, "nobody listens to the busker");
}
