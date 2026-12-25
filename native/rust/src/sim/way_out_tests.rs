use std::sync::Arc;

use super::super::follow::Follow;
use super::super::lanes::Piece;
use super::super::rng::GodotRng;
use super::super::router::LaneRouter;
use super::super::traffic_events::Stall;
use super::*;

const DT: f64 = 0.05;
/// Number of the car standing in the middle of the junction.
const MIDDLE: i64 = 90;

/// Two streets across each other (lane 0, path 1, lane 2 and lane 3, path 4, lane 5), a car
/// just before the junction on each, and a spot in the middle (path 6).
fn crossing() -> TrafficSim {
    let at = |a: f32, b: f32| [a, 0.0, b];
    let way = |kind, from: f32, to: f32, turned: bool| {
        let points = match turned {
            true => vec![at(from, 0.0), at(to, 0.0)],
            false => vec![at(0.0, from), at(0.0, to)],
        };
        Piece::new(kind, points, 8.0)
    };
    let mut pieces = Vec::new();
    for turned in [false, true] {
        let first = pieces.len() as i32;
        let mut into = way(Kind::Lane, -80.0, -9.0, turned);
        let mut over = way(Kind::Link, -9.0, 9.0, turned);
        (into.next, over.next) = (vec![first + 1], vec![first + 2]);
        pieces.extend([into, over, way(Kind::Lane, 9.0, 400.0, turned)]);
    }
    pieces.push(way(Kind::Link, 0.0, 1.0, false));
    let net = Arc::new(LaneNet { pieces });
    let router = LaneRouter::with_goals(net.clone(), vec![2, 5]);
    let mut sim = TrafficSim::new(net, router, GodotRng::new(1));
    // Somebody watches, else the car would just go on elsewhere (`jams`).
    sim.jams.others = vec![[20.0, 20.0]];
    add(&mut sim, 0, (0, 1), 55.0);
    sim
}

fn add(sim: &mut TrafficSim, id: i64, (piece, next): (i32, i32), s: f64) {
    let mut d = Driver::idle(id);
    (d.piece, d.next_piece, d.s) = (piece, next, s);
    (d.cruise, d.watched) = (8.0, true);
    let f = Follow::at(d.position(&sim.net), d.heading(&sim.net));
    sim.push_car(d, f);
}

/// A car standing in the middle for the whole test.
fn block(sim: &mut TrafficSim) {
    add(sim, MIDDLE, (6, -1), 0.0);
    sim.stalls.push(Stall {
        id: MIDDLE,
        left: 9999.0,
    });
}

/// Drives for so long; returns when (s) the first car was through.
fn run(sim: &mut TrafficSim, extra: &[[f32; 2]], seconds: f64) -> Option<f64> {
    let mut out = None;
    for k in 0..(seconds / DT) as i64 {
        sim.step(DT, &[], extra, (k as f64 * DT * 1000.0) as i64);
        if sim.drivers[0].piece == 2 {
            out.get_or_insert(k as f64 * DT);
        }
        if !sim.drivers[0].past.is_empty() {
            assert!(sim.drivers[0].speed < 2.6, "faster than walking pace");
        }
        assert!(sim.way_out.exits.len() < 2, "two at one junction");
    }
    out
}

#[test]
fn drives_through_another_car_after_a_long_time() {
    let mut sim = crossing();
    block(&mut sim);
    assert_eq!(run(&mut sim, &[], LONG), None);
    assert_eq!(sim.way_out.used, 0);
    let out = run(&mut sim, &[], 30.0).expect("still stuck");
    assert!(out < 15.0, "out after {out} s more");
    assert_eq!(sim.way_out.used, 1);
    assert!(sim.drivers[0].past.is_empty() && sim.drivers[0].speed > 5.0);
}

#[test]
fn one_after_the_other() {
    let mut sim = crossing();
    block(&mut sim);
    add(&mut sim, 1, (3, 4), 55.0);
    run(&mut sim, &[], LONG + 40.0);
    assert_eq!(sim.way_out.used, 2);
    let done = [0, 2].map(|i| (sim.drivers[i].piece, sim.drivers[i].pieces_done));
    assert_eq!(done, [(2, 2), (5, 2)]);
}

/// The lane behind the junction is full: one more squeezes in, but they do not pile up, and
/// once it moves on they come apart again.
#[test]
fn no_pile_behind_the_junction() {
    let mut sim = crossing();
    block(&mut sim);
    for (k, s) in [(0, 15.5), (1, 8.9), (2, 2.4)] {
        add(&mut sim, 80 + k, (2, -1), s);
    }
    add(&mut sim, 1, (0, 1), 48.0);
    let halt = |left| Stall { id: 80, left };
    sim.stalls.push(halt(700.0));
    run(&mut sim, &[], 650.0);
    let there = |sim: &TrafficSim| sim.drivers.iter().filter(|d| d.piece == 2).count();
    assert_eq!((there(&sim), sim.way_out.used), (4, 1));
    run(&mut sim, &[], 90.0);
    let mut on: Vec<f64> = (sim.drivers.iter().filter(|d| d.piece == 2))
        .map(|d| d.s)
        .collect();
    on.sort_by(f64::total_cmp);
    assert_eq!(on.len(), 5);
    assert!(on.windows(2).all(|w| w[1] - w[0] > 6.0), "{on:?}");
}

/// Whichever number the front one has.
#[test]
fn cars_on_top_of_each_other_come_apart() {
    for (first, second) in [(2.6, 2.3), (2.3, 2.6)] {
        let mut sim = crossing();
        add(&mut sim, 1, (2, -1), first);
        add(&mut sim, 2, (2, -1), second);
        run(&mut sim, &[], 20.0);
        let apart = (sim.drivers[1].s - sim.drivers[2].s).abs();
        assert!(apart > 6.0, "{apart} m apart");
    }
}

#[test]
fn never_through_a_player_or_their_car() {
    let mut sim = crossing();
    assert_eq!(run(&mut sim, &[[0.0, 0.0]], 400.0), None);
    assert!(sim.way_out.used > 0);
    let z = sim.drivers[0].position(&sim.net)[1];
    assert!(z < -4.0, "at {z}");
}

#[test]
fn never_through_people_or_animals() {
    // Dogs and pets walk on the leash of somebody in this list, they have no entry of their own.
    let mut sim = crossing();
    block(&mut sim);
    sim.people = vec![[0.3, 0.0]];
    assert_eq!(run(&mut sim, &[], 400.0), None);
    assert!(sim.way_out.used > 0);
    let z = sim.drivers[0].position(&sim.net)[1];
    assert!(z < -2.5, "at {z}");
    sim.people.clear();
    assert!(
        run(&mut sim, &[], 200.0).is_some(),
        "goes once they are gone"
    );
}

#[test]
fn never_through_a_vehicle_on_a_call() {
    let mut sim = crossing();
    block(&mut sim);
    sim.drivers[1].siren = true;
    assert_eq!(run(&mut sim, &[], 400.0), None);
    assert!(sim.way_out.used > 0);
    let z = sim.drivers[0].position(&sim.net)[1];
    assert!(z < -4.0, "at {z}");
}

#[test]
fn a_red_light_still_counts() {
    let mut sim = crossing();
    let mut net = (*sim.net).clone();
    net.pieces[0].light = 0;
    sim.net = Arc::new(net);
    sim.lights.approach_intersection = vec![0];
    sim.lights.approach_axis = vec![1];
    sim.lights.times = vec![1.0];
    assert_eq!(run(&mut sim, &[], 300.0), None);
    assert_eq!(sim.way_out.used, 0);
}

#[test]
fn the_same_course_every_time() {
    let course = || {
        let mut sim = crossing();
        block(&mut sim);
        add(&mut sim, 1, (3, 4), 55.0);
        run(&mut sim, &[], LONG + 9.0);
        let state = |d: &Driver| (d.piece, d.s.to_bits(), d.speed.to_bits());
        sim.drivers.iter().map(state).collect::<Vec<_>>()
    };
    assert_eq!(course(), course());
}
