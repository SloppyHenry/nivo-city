//! An ambulance drives to its call through cars that make way.

use std::sync::Arc;

use super::super::driver::Driver;
use super::super::lanes::Piece;
use super::super::rng::GodotRng;
use super::super::router::LaneRouter;
use super::*;

/// A straight street of 300 m; cars `at` these distances, the first one with number `id`.
fn street(id: i64, at: &[f64]) -> TrafficSim {
    let lane = Piece::new(Kind::Lane, vec![[0.0, 0.0, 0.0], [0.0, 0.0, 300.0]], 13.0);
    let net = Arc::new(LaneNet { pieces: vec![lane] });
    let router = LaneRouter::with_goals(net.clone(), Vec::new());
    let mut sim = TrafficSim::new(net.clone(), router, GodotRng::new(1));
    sim.spawn(at.len(), 4);
    for (k, &s) in at.iter().enumerate() {
        let mut r = Route {
            router: &sim.router,
            gate: &mut sim.gate,
            rng: &mut sim.rng,
        };
        let n = if k == 0 { id } else { 20 + k as i64 };
        sim.drivers[k] = Driver::setup(n, -1, 0, s, &mut r, &net);
    }
    sim
}

fn run(sim: &mut TrafficSim, s: f64, calls: &[(u8, [f32; 2])]) {
    for k in 0..(s * 20.0) as i64 {
        set_calls(sim, calls);
        sim.step(0.05, &[], &[], k * 50);
    }
}

#[test]
fn the_ambulance_passes_the_cars_making_way_and_stops_at_the_scene() {
    let mut sim = street(AMBULANCE_CAR, &[10.0, 45.0]);
    let call = [(AMBULANCE, [3.0, 200.0])];
    run(&mut sim, 4.0, &call);
    assert!(sim.drivers[1].aside > 0.0, "the car ahead makes way");
    assert!(sim.drivers[0].siren && sim.signals[0].siren);
    run(&mut sim, 40.0, &call);
    let (unit, at, there) = units(&sim)[0];
    assert!(unit == AMBULANCE && there, "arrived at {at:?}");
    assert!((at[1] - 200.0).abs() < 20.0);
    let s = sim.drivers[0].s;
    run(&mut sim, 10.0, &call);
    assert_eq!(sim.drivers[0].s, s, "stands at the scene");
    set_calls(&mut sim, &[]);
    run(&mut sim, 3.0, &[]);
    assert!(sim.drivers[0].s > s && !sim.drivers[0].siren, "drives on");
    let aside = sim.drivers.iter().any(|d| d.aside != 0.0);
    assert!(!aside, "everybody is back in the middle of the lane");
}

#[test]
fn a_scene_far_from_the_road_is_reached_from_the_road() {
    let mut sim = street(AMBULANCE_CAR, &[10.0]);
    let call = [(AMBULANCE, [40.0, 200.0])];
    run(&mut sim, 60.0, &call);
    let (_, at, there) = units(&sim)[0];
    assert!(there && (at[1] - 200.0).abs() < 10.0, "stands at {at:?}");
}

#[test]
fn no_unit_without_its_car() {
    let mut sim = street(3, &[10.0]);
    run(&mut sim, 1.0, &[(POLICE, [0.0, 100.0])]);
    assert!(units(&sim).is_empty());
}

#[test]
fn stuck_near_the_scene_the_crew_walks_the_rest() {
    let mut sim = street(AMBULANCE_CAR, &[10.0, 145.0]);
    sim.stalls.push(super::super::traffic_events::Stall {
        id: 21,
        left: 1000.0,
    });
    sim.drivers[0].factor = 1.0;
    let call = [(AMBULANCE, [3.0, 165.0])];
    run(&mut sim, 60.0, &call);
    assert!(units(&sim)[0].2, "arrived at {:?}", units(&sim)[0].1);
}
