//! A car stuck behind the player honks; a car meeting a wrong-way player stops short,
//! edges aside and honks.

use std::sync::Arc;

use super::super::driver::{Driver, Route};
use super::super::lanes::{Kind, LaneNet, Piece};
use super::super::rng::GodotRng;
use super::super::router::LaneRouter;
use super::*;

/// One car on a straight 300 m lane along +z, 10 m in.
fn one_car() -> TrafficSim {
    let lane = Piece::new(Kind::Lane, vec![[0.0, 0.0, 0.0], [0.0, 0.0, 300.0]], 13.0);
    let net = Arc::new(LaneNet { pieces: vec![lane] });
    let router = LaneRouter::with_goals(net.clone(), Vec::new());
    let mut sim = TrafficSim::new(net.clone(), router, GodotRng::new(1));
    sim.spawn(1, 4);
    let mut r = Route {
        router: &sim.router,
        gate: &mut sim.gate,
        rng: &mut sim.rng,
    };
    sim.drivers[0] = Driver::setup(0, -1, 0, 10.0, &mut r, &net);
    sim
}

#[test]
fn stuck_behind_the_player_honks_after_a_while() {
    let mut sim = one_car();
    let (mut first, mut honks, mut was) = (None, 0, false);
    for k in 0..400 {
        sim.step(0.05, &[], &[[0.0, 40.0]], k * 50);
        let on = sim.signals[0].honk > 0.0;
        if on && !was {
            honks += 1;
            first.get_or_insert(k);
        }
        was = on;
    }
    let first = first.expect("never honked");
    assert!(first > 40, "honked at once ({first})");
    assert!(honks >= 2, "honks {honks}");
    let s = sim.drivers[0].s;
    assert!(s < 40.0 - 4.0, "drove into the obstacle: {s}");
}

#[test]
fn free_road_no_honk() {
    let mut sim = one_car();
    for k in 0..200 {
        sim.step(0.05, &[], &[], k * 50);
        assert_eq!(sim.signals[0].honk, 0.0);
    }
}

#[test]
fn wrong_way_player_is_met_with_brakes_horn_and_room() {
    let mut sim = one_car();
    for k in 0..100 {
        sim.step(0.05, &[], &[], k * 50);
    }
    let at = sim.drivers[0].s as f32 + 40.0;
    sim.player = Some(PlayerCar {
        at: [0.3, at],
        yaw: std::f32::consts::PI,
        vel: [0.0, -8.0],
    });
    let mut honked = false;
    for k in 100..300 {
        sim.step(0.05, &[], &[], k * 50);
        honked |= sim.signals[0].honk > 0.0;
    }
    assert!(sim.wrong_way, "not seen as wrong way");
    assert!(honked, "no honk");
    assert!(sim.signals[0].nudge > 0.5, "nudge {}", sim.signals[0].nudge);
    let gap = at as f64 - sim.drivers[0].s;
    assert!(gap > 8.0, "came too close: {gap}");
    assert!(
        sim.drivers[0].speed < 0.5,
        "still driving {}",
        sim.drivers[0].speed
    );
}

#[test]
fn breakdown_stands_with_hazard_lights_then_drives_on() {
    let mut sim = one_car();
    for k in 0..40 {
        sim.step(0.05, &[], &[], k * 50);
    }
    let at = sim.drivers[0].position(&sim.net);
    assert!(super::super::traffic_events::start(&mut sim, at, 10.0).is_some());
    assert!(
        !super::super::traffic_events::start(&mut sim, at, 10.0).is_some(),
        "same car twice"
    );
    for k in 0..100 {
        sim.step(0.05, &[], &[], 3000 + k * 50);
    }
    assert_eq!(sim.drivers[0].speed, 0.0);
    assert!(
        super::super::traffic_signals::flags(&sim, 0) & super::super::traffic_signals::HAZARD != 0
    );
    for k in 0..400 {
        sim.step(0.05, &[], &[], 9000 + k * 50);
    }
    assert!(sim.drivers[0].speed > 1.0, "never drove on");
    assert_eq!(
        super::super::traffic_signals::flags(&sim, 0) & super::super::traffic_signals::HAZARD,
        0
    );
}
