use std::sync::Arc;

use super::super::driver::Driver;
use super::super::lanes::{Kind, Piece};
use super::super::rng::GodotRng;
use super::super::router::LaneRouter;
use super::super::traffic_events::Stall;
use super::*;

/// Ten streets side by side, 100 m apart, each a loop of its own; car `k` stands on street `k`.
fn town(cars: usize) -> TrafficSim {
    let street = |k: usize| {
        let x = 100.0 * k as f32;
        let mut p = Piece::new(Kind::Lane, vec![[x, 0.0, 0.0], [x, 0.0, 80.0]], 8.0);
        p.next = vec![k as i32];
        p
    };
    let net = Arc::new(LaneNet {
        pieces: (0..10).map(street).collect(),
    });
    let router = LaneRouter::with_goals(net.clone(), vec![0]);
    let mut sim = TrafficSim::new(net, router, GodotRng::new(3));
    for id in 0..cars {
        add(&mut sim, id as i32, 70.0);
    }
    sim
}

fn add(sim: &mut TrafficSim, lane: i32, s: f64) {
    let mut d = Driver::idle(sim.drivers.len() as i64);
    (d.piece, d.next_piece, d.s) = (lane, lane, s);
    let f = Follow::at(d.position(&sim.net), d.heading(&sim.net));
    sim.push_car(d, f);
}

/// Only the net, the cars do not move by themselves.
fn wait(sim: &mut TrafficSim, seconds: f64) {
    for _ in 0..(seconds * 10.0) as usize {
        step(sim, 0.1);
        sim.frame += 1;
    }
}

#[test]
fn a_stuck_car_goes_on_far_from_all_players() {
    let mut sim = town(1);
    sim.jams.others = vec![[70.0, 70.0], [300.0, 0.0]];
    wait(&mut sim, 89.0);
    assert_eq!(sim.jams.moved, 0, "a red light may last");
    wait(&mut sim, 3.0);
    assert_eq!((sim.jams.moved, sim.drivers.len()), (1, 1));
    let at = sim.drivers[0].position(&sim.net);
    for p in &sim.jams.others {
        assert!(dist(at, *p) >= AWAY, "{at:?}");
    }
}

#[test]
fn nobody_sees_a_car_vanish_beside_them() {
    // The second of two players of a server stands near it; there is no camera.
    let mut sim = town(1);
    sim.jams.others = vec![[900.0, 0.0], [0.0, 20.0]];
    wait(&mut sim, 200.0);
    assert_eq!(sim.jams.moved, 0);
    // The player with the camera: far off in the picture later than behind their back.
    for (z, watched, seconds, moved) in [
        (20.0, true, 200.0, 0),
        (20.0, false, 95.0, 1),
        (40.0, false, 200.0, 0),
        (-10.0, true, 115.0, 0),
        (-10.0, true, 125.0, 1),
    ] {
        let mut sim = town(1);
        sim.jams.eye = Some([0.0, z]);
        sim.drivers[0].watched = watched;
        wait(&mut sim, seconds);
        assert_eq!(sim.jams.moved, moved, "{z} {watched} {seconds}");
    }
}

#[test]
fn a_junction_empties_one_by_one() {
    let mut sim = town(1);
    for s in [60.0, 50.0, 40.0] {
        add(&mut sim, 0, s);
    }
    wait(&mut sim, 92.0);
    assert_eq!(sim.jams.moved, 1);
    wait(&mut sim, 4.0);
    assert_eq!(sim.jams.moved, 2);
    assert_eq!(sim.drivers.len(), 4);
}

#[test]
fn cars_on_duty_stay() {
    let mut sim = town(4);
    sim.drivers[0].siren = true;
    sim.drivers[1].halt = true;
    sim.drivers[2].id = FIRST_ID;
    sim.stalls = vec![Stall { id: 3, left: 500.0 }];
    wait(&mut sim, 200.0);
    assert_eq!(sim.jams.moved, 0);
}

#[test]
fn a_server_counts_cars_near_any_player_as_seen() {
    for (z, seen) in [(30.0, true), (100.0, true), (300.0, false)] {
        let mut sim = town(1);
        let p = sim.drivers[0].position(&sim.net);
        sim.jams.others = vec![[p[0] + 900.0, p[1]], [p[0], p[1] + z]];
        watch_beside(&mut sim);
        assert_eq!(sim.drivers[0].watched, seen, "{z}");
    }
}
