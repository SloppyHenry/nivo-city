//! A broken-down car stands still with hazard lights and drives on afterwards.

use std::sync::Arc;

use super::super::driver::{Driver, Route};
use super::super::lanes::{LaneNet, Piece};
use super::super::rng::GodotRng;
use super::super::router::LaneRouter;
use super::*;

#[test]
fn a_breakdown_stops_the_car_until_it_is_over() {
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
    assert!(start(&mut sim, [90.0, 90.0], 30.0).is_none(), "too far");
    let at = start(&mut sim, [4.0, 12.0], 30.0).expect("the car next to it");
    sim.step(0.05, &[], &[], 0);
    let s = sim.drivers[0].s;
    (1..500).for_each(|k| sim.step(0.05, &[], &[], k * 50));
    assert_eq!(sim.drivers[0].s, s, "it stands");
    assert!(sim.signals[0].hazard && sim.drivers[0].respawns == 0);
    end(&mut sim, at);
    (0..60).for_each(|k| sim.step(0.05, &[], &[], k * 50));
    assert!(sim.drivers[0].s > s + 2.0 && !sim.signals[0].hazard);
}
