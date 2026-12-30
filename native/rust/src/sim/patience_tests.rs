use std::sync::Arc;

use super::super::follow::Follow;
use super::super::lanes::Piece;
use super::super::rng::GodotRng;
use super::super::router::LaneRouter;
use super::*;

const DT: f64 = 0.05;

/// A side street (lane 0, path 1, lane 2) across a busy loop (lane 3, path 4, lane 3 again).
fn crossing(cars: usize) -> TrafficSim {
    let at = |x: f32, z: f32| [x, 0.0, z];
    let mut side = Piece::new(Kind::Lane, vec![at(0.0, 80.0), at(0.0, 6.0)], 8.0);
    let mut over = Piece::new(Kind::Link, vec![at(0.0, 6.0), at(0.0, -6.0)], 8.0);
    let away = Piece::new(Kind::Lane, vec![at(0.0, -6.0), at(0.0, -300.0)], 8.0);
    let far = [
        (6.0, 0.0),
        (70.0, 0.0),
        (70.0, 140.0),
        (-70.0, 140.0),
        (-70.0, 0.0),
        (-6.0, 0.0),
    ];
    let mut busy = Piece::new(Kind::Lane, far.map(|(x, z)| at(x, z)).to_vec(), 8.0);
    let mut path = Piece::new(Kind::Link, vec![at(-6.0, 0.0), at(6.0, 0.0)], 8.0);
    (side.next, over.next) = (vec![1], vec![2]);
    (busy.next, path.next) = (vec![4], vec![3]);
    let net = Arc::new(LaneNet {
        pieces: vec![side, over, away, busy, path],
    });
    let router = LaneRouter::with_goals(net.clone(), vec![2]);
    let mut sim = TrafficSim::new(net, router, GodotRng::new(1));
    sim.gate.conflicts.insert(1, vec![4]);
    sim.gate.conflicts.insert(4, vec![1]);
    add(&mut sim, 0, 1, 60.0);
    let room = sim.net.pieces[3].length as f64 / cars.max(1) as f64;
    for k in 0..cars {
        add(&mut sim, 3, 4, room * (k as f64 + 0.5));
    }
    sim
}

fn add(sim: &mut TrafficSim, lane: i32, next: i32, s: f64) {
    let mut d = Driver::idle(sim.drivers.len() as i64);
    (d.piece, d.next_piece, d.s) = (lane, next, s);
    (d.cruise, d.watched) = (8.0, true);
    let f = Follow::at(d.position(&sim.net), d.heading(&sim.net));
    sim.push_car(d, f);
}

/// Drives for so long; returns when (s) the first car got into the junction.
fn run(sim: &mut TrafficSim, seconds: f64, mut look: impl FnMut(&mut TrafficSim)) -> Option<f64> {
    let mut into = None;
    for k in 0..(seconds / DT) as i64 {
        sim.step(DT, &[], &[], (k as f64 * DT * 1000.0) as i64);
        look(sim);
        if sim.drivers[0].piece != 0 {
            into.get_or_insert(k as f64 * DT);
        }
    }
    into
}

#[test]
fn who_waits_long_enough_goes_next() {
    let mut sim = crossing(40);
    let mut hardest = 0.0_f64;
    let mut speeds: Vec<f64> = sim.drivers.iter().map(|d| d.speed).collect();
    let mut nearest = f32::INFINITY;
    let into = run(&mut sim, 95.0, |s| {
        for (d, before) in s.drivers.iter().zip(&mut speeds) {
            if !s.gate.turns.is_empty() && d.yields.0 == Some(0) {
                hardest = hardest.max((*before - d.speed) / DT);
            }
            *before = d.speed;
        }
        let me = s.drivers[0].position(&s.net);
        for d in &s.drivers[1..] {
            nearest = nearest.min(dist(me, d.position(&s.net)));
        }
    });
    let into = into.expect("never got in");
    assert!((LONG..LONG + 25.0).contains(&into), "in after {into} s");
    assert_eq!(sim.patience.given, 1);
    assert!(nearest > 3.0, "{nearest} m apart");
    assert!(hardest < 4.0, "it stopped somebody with {hardest} m/s²");
    let flows = sim.drivers[1..].iter().filter(|d| d.speed > 1.0).count();
    assert!(flows > 20, "only {flows} drive on");
}

#[test]
fn nothing_changes_as_long_as_nobody_waits_long() {
    let mut sim = crossing(3);
    let into = run(&mut sim, 60.0, |s| assert!(s.gate.turns.is_empty()));
    assert!(into.is_some());
    assert_eq!(sim.patience.given, 0);
}

#[test]
fn no_turn_into_a_full_street_or_near_a_siren() {
    for (at, siren) in [(4.0, false), (60.0, true)] {
        let mut sim = crossing(40);
        sim.patience.rests = vec![([0.0, 6.0], 70.0)];
        run(&mut sim, 69.0, |_| ());
        assert!(sim.drivers[0].yields.1 > LONG);
        sim.patience.rests.clear();
        add(&mut sim, 2, -1, at);
        sim.drivers.last_mut().unwrap().siren = siren;
        step(&mut sim, DT);
        assert_eq!(sim.patience.given, 0);
        sim.drivers.last_mut().unwrap().s = 200.0;
        step(&mut sim, DT);
        assert_eq!(sim.patience.given, 1);
    }
}
