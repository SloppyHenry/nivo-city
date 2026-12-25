//! From the bay to the call and back into the bay.

use std::sync::Arc;

use super::super::lanes::{Kind, LaneNet, Piece};
use super::super::rng::GodotRng;
use super::super::router::LaneRouter;
use super::super::services::{AMBULANCE, FIRE};
use super::super::stations::{Place, bays, dist};
use super::super::traffic_services::{set_calls, units};
use super::*;

/// One block, driven round clockwise as seen from above; the fire station faces its lower side.
pub(crate) fn block() -> TrafficSim {
    let corners = [[-90.0, -20.0], [90.0, -20.0], [90.0, 80.0], [-90.0, 80.0]];
    let mut pieces = Vec::new();
    for i in 0..4 {
        let (a, b): ([f32; 2], [f32; 2]) = (corners[i], corners[(i + 1) % 4]);
        let ends = vec![[a[0], 0.0, a[1]], [b[0], 0.0, b[1]]];
        let mut p = Piece::new(Kind::Lane, ends, 13.0);
        p.next = vec![(i as i32 + 1) % 4];
        pieces.push(p);
    }
    let net = Arc::new(LaneNet { pieces });
    let router = LaneRouter::with_goals(net.clone(), vec![0, 1, 2, 3]);
    let mut sim = TrafficSim::new(net, router, GodotRng::new(1));
    let here = Place {
        x: [1.0, 0.0, 0.0],
        y: [0.0, 1.0, 0.0],
        z: [0.0, 0.0, 1.0],
        o: [0.0, 0.0, 0.0],
    };
    let list = bays(&sim.net, &[("oeffentlich/feuerwache".into(), here)], &[]);
    let ids = settle(&mut sim, list);
    assert_eq!(ids, vec![60000, 60001, 60003, 60004]);
    sim
}

pub(crate) fn run(sim: &mut TrafficSim, s: f32) {
    for k in 0..(s * 20.0) as i64 {
        sim.step(0.05, &[], &[], k * 50);
    }
}

fn phase(sim: &TrafficSim, id: i64) -> Phase {
    sim.stations.dock(id).unwrap().phase
}

/// Runs until `id` reaches a phase `ok` accepts; the seconds it took.
fn until(sim: &mut TrafficSim, id: i64, most: f32, ok: fn(Phase) -> bool) -> f32 {
    let mut t = 0.0;
    while !ok(phase(sim, id)) {
        let i = sim.drivers.iter().position(|d| d.id == id).unwrap();
        let before = sim.pose(i).at;
        run(sim, 0.05);
        let after = sim.pose(i).at;
        assert!(dist(before, after) < 1.6, "jumped {before:?} {after:?}");
        t += 0.05;
        assert!(t < most, "still {:?} at {after:?}", phase(sim, id));
    }
    t
}

#[test]
fn without_a_call_everybody_stays_in() {
    let mut sim = block();
    let before: Vec<_> = (0..4).map(|i| sim.pose(i).at).collect();
    run(&mut sim, 20.0);
    let after: Vec<_> = (0..4).map(|i| sim.pose(i).at).collect();
    assert_eq!(before, after);
}

#[test]
fn a_call_brings_the_car_out_to_the_scene_and_it_comes_home() {
    let mut sim = block();
    let bay = sim.pose(2).at;
    set_calls(&mut sim, &[(AMBULANCE, [88.0, 40.0])]);
    assert!(matches!(phase(&sim, 60003), Phase::Alarm(_)));
    run(&mut sim, 1.0);
    assert!(sim.signals[2].siren, "blue light while the gate goes up");
    assert_eq!(sim.pose(2).at, bay, "waits for the gate");
    let t = until(&mut sim, 60003, 20.0, |p| p == Phase::Away);
    assert!(t > GATE_TIME - 1.0);
    run(&mut sim, 25.0);
    let (unit, at, there) = units(&sim)[0];
    assert!(unit == AMBULANCE && there, "{at:?}");
    set_calls(&mut sim, &[]);
    assert!(!sim.signals[2].siren);
    until(&mut sim, 60003, 90.0, |p| p == Phase::Back);
    until(&mut sim, 60003, 40.0, |p| p == Phase::Parked);
    assert!(dist(sim.pose(2).at, bay) < 0.1, "{:?}", sim.pose(2).at);
    assert!(phase(&sim, 60000) == Phase::Parked, "the others stayed");
}

#[test]
fn a_call_that_ends_early_lets_it_back_in_at_once() {
    let mut sim = block();
    set_calls(&mut sim, &[(FIRE, [88.0, 40.0])]);
    until(&mut sim, 60001, 20.0, |p| p == Phase::Out);
    run(&mut sim, 1.0);
    set_calls(&mut sim, &[]);
    assert_eq!(phase(&sim, 60001), Phase::Back);
    until(&mut sim, 60001, 20.0, |p| p == Phase::Parked);
}

#[test]
fn traffic_waits_outside_the_swept_space() {
    let mut sim = block();
    let net = sim.net.clone();
    let mut r = Route {
        router: &sim.router,
        gate: &mut sim.gate,
        rng: &mut sim.rng,
    };
    let d = Driver::setup(3, -1, 0, 10.0, &mut r, &net);
    sim.push_car(d, Follow::default());
    let from = sim.stations.bays[1].way.as_ref().unwrap().from;
    // A guest's car blocks the exit, so the engine stands in the gate for a while.
    let gate = sim.stations.bays[1].gate();
    set_calls(&mut sim, &[(FIRE, [88.0, 40.0])]);
    for k in 0..240 {
        sim.step(0.05, &[], &[[gate[0], gate[1] - 3.0]], k * 50);
    }
    assert_eq!(phase(&sim, 60001), Phase::Out);
    let s = sim.drivers[4].s;
    assert!(s < from && s > from - 12.0, "{s} before {from}");
    until(&mut sim, 60001, 20.0, |p| p == Phase::Away);
    run(&mut sim, 5.0);
    assert!(sim.drivers[4].s > s + 5.0 || sim.drivers[4].piece != 0);
}

#[test]
fn a_taken_car_is_missed_but_nothing_breaks() {
    let mut sim = block();
    sim.remove(2);
    set_calls(&mut sim, &[(AMBULANCE, [88.0, 40.0])]);
    run(&mut sim, 2.0);
    assert!(units(&sim).is_empty());
}

/// The engines of an airfield stand far from every street: they stay where they are and the city
/// never waits for them.
#[test]
fn engines_without_a_way_to_the_street_are_not_called() {
    let mut sim = block();
    let far = Place {
        x: [1.0, 0.0, 0.0],
        y: [0.0, 1.0, 0.0],
        z: [0.0, 0.0, 1.0],
        o: [600.0, 0.0, 600.0],
    };
    let list = bays(
        &sim.net,
        &[("wachen/xxl_airfield_fire_station".into(), far)],
        &[],
    );
    assert_eq!(list.iter().filter(|b| b.unit == FIRE).count(), 2);
    assert!(list.iter().all(|b| b.way.is_none()));
    // Such a car is never the free one, however near the call is.
    assert!(free_unit(&sim, FIRE, [0.0, 0.0]).is_some());
    for bay in &mut sim.stations.bays {
        bay.way = None;
    }
    assert!(free_unit(&sim, FIRE, [0.0, 0.0]).is_none());
}
