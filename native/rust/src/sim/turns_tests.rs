use std::sync::Arc;

use super::super::driver::Driver;
use super::super::follow::Follow;
use super::super::lanes::{Kind, LaneNet, Piece};
use super::super::rng::GodotRng;
use super::super::router::LaneRouter;
use super::super::traffic::TrafficSim;
use super::*;

const DT: f64 = 0.05;

/// Two roads meeting at the origin under one light: from south and north, both turning left
/// (right-hand traffic, lanes 1.75 m off the middle). Pieces 0 to 2 come from the south.
fn junction() -> LaneNet {
    let mut pieces = Vec::new();
    for side in [1.0_f32, -1.0] {
        let at = |x: f32, z: f32| [x * side, 0.0, z * side];
        let first = pieces.len() as i32;
        let mut lane = Piece::new(Kind::Lane, vec![at(1.75, 80.0), at(1.75, 9.0)], 12.0);
        (lane.next, lane.light) = (vec![first + 1], 0);
        let bend = |t: f32| {
            let (u, r) = (1.0 - t, [1.75, 9.0]);
            let b = [2.0 * u * t * 1.75, 2.0 * u * t * -1.75];
            at(
                u * u * r[0] + b[0] - t * t * 9.0,
                u * u * r[1] + b[1] - t * t * 1.75,
            )
        };
        let way = (0..=12).map(|k| bend(k as f32 / 12.0)).collect();
        let mut link = Piece::new(Kind::Link, way, 6.0);
        (link.next, link.src) = (vec![first + 2], first);
        let exit = Piece::new(Kind::Lane, vec![at(-9.0, -1.75), at(-900.0, -1.75)], 12.0);
        pieces.extend([lane, link, exit]);
    }
    LaneNet { pieces }
}

/// Both cars reach the junction at the same moment, watched all the time.
fn sim(gated: bool) -> TrafficSim {
    let net = Arc::new(junction());
    let router = LaneRouter::with_goals(net.clone(), Vec::new());
    let mut s = TrafficSim::new(net, router, GodotRng::new(1));
    s.lights.approach_intersection = vec![0];
    s.lights.approach_axis = vec![0];
    if gated {
        s.gate_oncoming();
    }
    for (id, piece) in [(0, 0), (1, 3)] {
        let mut d = Driver::idle(id);
        (d.piece, d.next_piece, d.s, d.speed) = (piece, piece + 1, 40.0, 8.0);
        (d.cruise, d.watched) = (12.0, true);
        let f = Follow::at(d.position(&s.net), d.heading(&s.net));
        s.push_car(d, f);
    }
    s
}

/// Runs for `seconds`; the time each car took to its exit lane, and the closest they came.
fn run(s: &mut TrafficSim, seconds: f64) -> ([Option<f64>; 2], f32) {
    let (mut through, mut near) = ([None; 2], f32::INFINITY);
    for k in 0..(seconds / DT) as i64 {
        s.lights.times = vec![0.0];
        s.step(DT, &[], &[], (k as f64 * DT * 1000.0) as i64);
        let p = s.positions(&s.net);
        near = near.min(apart(p[0], p[1]));
        for (i, t) in through.iter_mut().enumerate() {
            if s.drivers[i].piece % 3 == 2 {
                t.get_or_insert(k as f64 * DT);
            }
        }
    }
    (through, near)
}

#[test]
fn oncoming_left_turns_exclude_each_other() {
    let hits = oncoming(&junction());
    assert_eq!(hits.get(&1), Some(&vec![4]));
    assert_eq!(hits.get(&4), Some(&vec![1]));
}

#[test]
fn oncoming_left_turns_go_one_after_the_other() {
    let (through, near) = run(&mut sim(true), 60.0);
    assert!(
        through.iter().all(|t| t.is_some_and(|t| t < 30.0)),
        "{through:?}"
    );
    assert!(near > 3.0, "they touched: {near}");
}

/// Without that rule they meet nose to nose; then one drives past the other.
#[test]
fn a_ring_of_waiting_cars_comes_apart() {
    let mut s = sim(false);
    let (through, near) = run(&mut s, 60.0);
    let late = |limit: f64| move |t: &Option<f64>| t.is_none_or(|t| t > limit);
    assert!(
        through.iter().any(late(10.0)),
        "never stood: {through:?} {near}"
    );
    assert!(!through.iter().any(late(40.0)), "{through:?}");
    let done = |d: &Driver| d.past.is_empty() && d.respawns == 0;
    assert!(s.drivers.iter().all(done));
}
