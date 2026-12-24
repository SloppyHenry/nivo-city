//! Taking a car over from the traffic of a server and giving it back.

use super::super::services::{AMBULANCE, FIRE};
use super::super::station_runs::Phase;
use super::super::station_runs::tests::{block, run};
use super::super::traffic_services::{set_calls, units};
use super::*;

fn index(sim: &TrafficSim, id: i64) -> Option<usize> {
    sim.drivers.iter().position(|d| d.id == id)
}

/// The block with its bays and three ordinary cars.
fn city() -> TrafficSim {
    let mut sim = block();
    assert_eq!(sim.spawn(3, 4).len(), 3);
    run(&mut sim, 2.0);
    sim
}

/// A player at the door of `id` takes it.
fn grab(sim: &mut TrafficSim, id: i64) -> [f32; 2] {
    let at = sim.pose(index(sim, id).unwrap()).at;
    let i = sim.take(id, [at[0] + 1.5, at[1]]).unwrap();
    assert_eq!(sim.drivers[i].id, id);
    sim.remove(i);
    at
}

#[test]
fn the_first_one_gets_the_car_the_second_one_does_not() {
    let mut sim = city();
    let at = grab(&mut sim, 1);
    assert_eq!(index(&sim, 1), None);
    assert_eq!(sim.take(1, at), Err(Refusal::Gone));
    assert_eq!(sim.drivers.len(), 6, "only this one is gone");
}

#[test]
fn unknown_numbers_and_distant_players_are_refused() {
    let mut sim = city();
    let at = sim.pose(index(&sim, 2).unwrap()).at;
    assert_eq!(sim.take(999, at), Err(Refusal::Gone));
    assert_eq!(sim.take(2, [at[0] + 40.0, at[1]]), Err(Refusal::TooFar));
    assert_eq!(sim.take(2, [f32::NAN, at[1]]), Err(Refusal::TooFar));
    assert!(sim.taken.is_empty());
    assert!(
        sim.take(2, [at[0] + 10.0, at[1]]).is_ok(),
        "seen a bit late"
    );
}

#[test]
fn it_comes_back_under_its_number_once_nobody_has_it() {
    let mut sim = city();
    grab(&mut sim, 1);
    for _ in 0..500 {
        assert!(sim.rest_taken(0.2, &[1]).is_empty(), "still driven");
    }
    assert!(sim.rest_taken(REST - 1.0, &[]).is_empty(), "too early");
    assert!(sim.rest_taken(0.5, &[1]).is_empty(), "connected again");
    assert!(sim.rest_taken(REST - 1.0, &[]).is_empty(), "counts anew");
    assert_eq!(sim.rest_taken(1.5, &[]), vec![1]);
    let player = [0.0, -20.0];
    assert!(sim.bring_back(1, &[player]));
    let i = index(&sim, 1).unwrap();
    assert_eq!(i, sim.drivers.len() - 1);
    assert!(
        dist(sim.pose(i).at, player) > AWAY - 5.0,
        "not next to a player"
    );
    assert!(sim.taken.is_empty());
    assert!(!sim.bring_back(1, &[]), "never twice");
    run(&mut sim, 5.0);
    assert!(sim.take(1, sim.pose(i).at).is_ok(), "to be taken again");
}

#[test]
fn no_room_away_from_the_players_means_waiting() {
    let mut sim = city();
    grab(&mut sim, 0);
    let everywhere: Vec<_> = (-2..3)
        .flat_map(|x| (-1..3).map(move |z| [x as f32 * 50.0, z as f32 * 40.0]))
        .collect();
    assert!(!sim.bring_back(0, &everywhere));
    assert_eq!(sim.taken.len(), 1, "still missing");
    assert!(sim.bring_back(0, &[]));
}

#[test]
fn a_car_of_a_bay_leaves_it_empty_and_stands_in_it_again() {
    let mut sim = city();
    let id = FIRST_ID;
    let at = grab(&mut sim, id);
    set_calls(&mut sim, &[(FIRE, [-60.0, 80.0])]);
    run(&mut sim, 30.0);
    assert_eq!(index(&sim, id), None, "answers no call");
    set_calls(&mut sim, &[]);
    assert!(!sim.bring_back(id, &[at]), "somebody stands in the bay");
    assert!(sim.bring_back(id, &[[at[0] + 30.0, at[1]]]));
    let i = index(&sim, id).unwrap();
    assert!(dist(sim.pose(i).at, at) < 0.1, "back in its bay");
    assert_eq!(sim.stations.dock(id).unwrap().phase, Phase::Parked);
    let docks = sim.stations.docks.iter().filter(|k| k.id == id).count();
    assert_eq!(docks, 1);
    run(&mut sim, 5.0);
    assert!(dist(sim.pose(i).at, at) < 0.1);
}

#[test]
fn a_car_taken_on_a_call_comes_back_parked() {
    let mut sim = city();
    set_calls(&mut sim, &[(FIRE, [-60.0, 80.0])]);
    run(&mut sim, 12.0);
    let out = (sim.stations.docks.iter())
        .find(|k| k.phase != Phase::Parked)
        .map(|k| k.id)
        .expect("nobody answered");
    grab(&mut sim, out);
    run(&mut sim, 3.0);
    set_calls(&mut sim, &[]);
    run(&mut sim, 1.0);
    assert!(sim.bring_back(out, &[]));
    assert_eq!(sim.stations.dock(out).unwrap().phase, Phase::Parked);
}

/// Like the host, which hands the open calls over five times a second.
fn host(sim: &mut TrafficSim, calls: &[(u8, [f32; 2])], s: f32) {
    for _ in 0..(s * 5.0) as i64 {
        set_calls(sim, calls);
        run(sim, 0.2);
    }
}

#[test]
fn another_car_answers_the_call_of_one_taken_on_its_way() {
    let mut sim = city();
    let call = [(FIRE, [-60.0, 80.0])];
    host(&mut sim, &call, 12.0);
    let phase = |sim: &TrafficSim, id: i64| sim.stations.dock(id).unwrap().phase;
    let engines = [FIRST_ID, FIRST_ID + 1];
    let first = engines
        .into_iter()
        .find(|&id| phase(&sim, id) == Phase::Away);
    let first = first.expect("nobody on the way");
    let other = engines[0] + engines[1] - first;
    assert_eq!(phase(&sim, other), Phase::Parked);
    grab(&mut sim, first);
    host(&mut sim, &call, 0.2);
    let next = phase(&sim, other);
    assert!(matches!(next, Phase::Alarm(_)), "{next:?}");
    host(&mut sim, &call, 60.0);
    let there = units(&sim);
    assert!(there.len() == 1 && there[0].2, "{there:?}");
    // Nobody left: no car is on its way, so the call ends.
    grab(&mut sim, other);
    host(&mut sim, &call, 1.0);
    assert!(units(&sim).is_empty());
}

#[test]
fn a_car_taken_in_its_open_gate_comes_back_dark() {
    let mut sim = city();
    let id = FIRST_ID + 3;
    let bay = sim.pose(index(&sim, id).unwrap()).at;
    let call = [(AMBULANCE, [-60.0, 80.0])];
    host(&mut sim, &call, 4.0);
    let i = index(&sim, id).unwrap();
    assert_eq!(sim.stations.dock(id).unwrap().phase, Phase::Out);
    let open = |sim: &TrafficSim, i: usize| {
        sim.stations.bays[3].open_for(sim.pose(i).at, sim.signals[i].siren)
    };
    assert!(sim.signals[i].siren && open(&sim, i));
    grab(&mut sim, id);
    host(&mut sim, &[], 5.0);
    assert!(sim.bring_back(id, &[]));
    host(&mut sim, &[], 1.0);
    let i = index(&sim, id).unwrap();
    assert!(dist(sim.pose(i).at, bay) < 0.1);
    assert!(!sim.drivers[i].siren && !sim.signals[i].siren && !sim.signals[i].hazard);
    assert!(!open(&sim, i), "the gate stays shut");
}
