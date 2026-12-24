use std::sync::Arc;

use super::super::follow::Follow;
use super::super::lanes::Piece;
use super::super::rng::GodotRng;
use super::super::router::LaneRouter;
use super::*;

#[test]
fn finds_each_ring_once() {
    // 0 -> 1 -> 2 -> 0 with 3 queueing behind it, 4 <-> 5, 6 behind something else.
    let next = [1, 2, 0, 1, 5, 4].map(Some);
    let next: Vec<_> = next.into_iter().chain([None]).collect();
    assert_eq!(rings(&next), vec![vec![0, 1, 2], vec![4, 5]]);
}

/// Two junctions with only 5 m of road between them, one lane each way. Per direction: turn
/// path into the short road (0, 3), the road (1, 4), the path out of it (2, 5), which
/// crosses the path of the others into the road.
fn short_road() -> TrafficSim {
    let mut net = LaneNet::default();
    for (x, dir) in [(0.0_f32, 1.0_f32), (4.5, -1.0)] {
        let at = |z: f32| [x, 0.0, z * dir];
        let first = net.pieces.len() as i32;
        let mut into = Piece::new(Kind::Link, vec![at(-32.5), at(-2.5)], 8.0);
        let mut road = Piece::new(Kind::Lane, vec![at(-2.5), at(2.5)], 8.0);
        let mut out = Piece::new(Kind::Link, vec![at(2.5), at(32.5)], 8.0);
        (into.next, road.next) = (vec![first + 1], vec![first + 2]);
        out.next = vec![first];
        net.pieces.extend([into, road, out]);
    }
    let net = Arc::new(net);
    let router = LaneRouter::with_goals(net.clone(), Vec::new());
    let mut sim = TrafficSim::new(net, router, GodotRng::new(1));
    for (a, b) in [(2, 3), (3, 2), (5, 0), (0, 5)] {
        sim.gate.conflicts.insert(a, vec![b]);
    }
    for (id, piece, s) in [(0, 1, 2.5), (1, 0, 25.0), (2, 4, 2.5), (3, 3, 25.0)] {
        let mut d = Driver::idle(id);
        (d.piece, d.next_piece, d.s) = (piece, piece + 1, s);
        (d.cruise, d.watched) = (8.0, true);
        if piece % 3 == 0 {
            sim.gate.try_enter(piece, id, 0, &[]).expect("free");
            d.held = piece;
        }
        let f = Follow::at(d.position(&sim.net), d.heading(&sim.net));
        sim.push_car(d, f);
    }
    sim
}

/// Each car on the short road waits for the one turning in from the other side, which waits
/// for room on it: nobody is nose to nose, still nobody could go on.
#[test]
fn a_ring_over_two_junctions_comes_apart() {
    let mut sim = short_road();
    let mut first = None;
    for k in 0..500 {
        sim.step(0.05, &[], &[], k * 50);
        if sim.drivers.iter().any(|d| d.pieces_done > 0) {
            first.get_or_insert(k as f64 * 0.05);
        }
    }
    let first = first.expect("all still stuck");
    assert!(
        (PATIENCE..12.0).contains(&first),
        "one goes after {first} s"
    );
    let done: Vec<i64> = sim.drivers.iter().map(|d| d.pieces_done).collect();
    assert!(done.iter().all(|&n| n > 0), "still stuck: {done:?}");
}
