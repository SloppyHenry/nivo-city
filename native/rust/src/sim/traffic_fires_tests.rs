//! A wreck smokes until the fire brigade has been there.

use super::super::driver::Driver;
use super::super::follow::Follow;
use super::super::station_runs::Phase;
use super::super::station_runs::tests::{block, run};
use super::super::traffic::TrafficSim;
use super::super::traffic_services::set_calls;

/// The block with car 3 written off on its far side.
fn crash() -> (TrafficSim, usize) {
    let mut sim = block();
    let mut d = Driver::idle(3);
    (d.piece, d.s, d.next_piece) = (1, 40.0, 2);
    let at = d.position(&sim.net);
    sim.push_car(d, Follow::standing(at, [0.0, 1.0]));
    let i = sim.drivers.len() - 1;
    sim.damage[i].total = 0.95;
    assert!(sim.ram([at[0], at[1] - 3.9], 0.0, [0.0, 12.0], None) > 0.0);
    (sim, i)
}

#[test]
fn the_engine_comes_and_the_wreck_waits_for_it() {
    let (mut sim, i) = crash();
    run(&mut sim, 6.0);
    assert_eq!(sim.services.fires.len(), 1);
    assert!(sim.stations.dock(60001).unwrap().phase != Phase::Parked);
    run(&mut sim, 20.0);
    assert!(sim.wrecks[i].is_some(), "still smoking");
    run(&mut sim, 60.0);
    assert!(sim.services.fires.is_empty());
    assert!(sim.wrecks[i].is_none(), "towed away");
    run(&mut sim, 60.0);
    assert_eq!(sim.stations.dock(60001).unwrap().phase, Phase::Parked);
}

#[test]
fn without_a_station_nothing_changes() {
    let (mut sim, i) = crash();
    sim.stations = Default::default();
    run(&mut sim, 5.0);
    assert!(sim.services.fires.is_empty());
    run(&mut sim, 26.0);
    assert!(sim.wrecks[i].is_none());
}

#[test]
fn no_wreck_waits_forever_for_engines_players_took() {
    let (mut sim, i) = crash();
    run(&mut sim, 6.0);
    assert_eq!(sim.services.fires.len(), 1);
    for id in [60000, 60001] {
        let k = sim.drivers.iter().position(|d| d.id == id).unwrap();
        let at = sim.pose(k).at;
        let k = sim.take(id, at).unwrap();
        sim.remove(k);
    }
    let i = i - 2;
    assert_eq!(sim.drivers[i].id, 3);
    for _ in 0..260 {
        set_calls(&mut sim, &[]);
        run(&mut sim, 0.5);
    }
    assert!(sim.services.fires.is_empty());
    assert!(sim.wrecks[i].is_none(), "towed away");
}
