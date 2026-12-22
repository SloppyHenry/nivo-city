//! Tests of [`super::driver`].

use std::sync::Arc;

use super::crowd_traits;
use super::driver::*;
use super::driver_stop::YIELD_BACK;
use super::gate::Gate;
use super::lanes::Piece;
use super::lanes::{Kind, LaneNet};
use super::lights::Lights;
use super::rng::GodotRng;
use super::router::LaneRouter;

/// One straight lane of `len` m at 13 m/s, followed by a junction link and an exit
/// lane whose crossing is `cw`.
fn road(len: f32) -> LaneNet {
    let lane = |a: f32, b: f32| Piece::new(Kind::Lane, vec![[0.0, 0.0, a], [0.0, 0.0, b]], 13.0);
    let mut first = lane(0.0, len);
    first.next = vec![1];
    let mut link = Piece::new(
        Kind::Link,
        vec![[0.0, 0.0, len], [0.0, 0.0, len + 12.0]],
        8.0,
    );
    link.next = vec![2];
    let mut exit = lane(len + 12.0, len + 200.0);
    exit.cw_out = 0;
    LaneNet {
        pieces: vec![first, link, exit],
    }
}

fn run(
    net: &LaneNet,
    d: &mut Driver,
    steps: usize,
    dt: f64,
    crosswalks: &[bool],
    lead: impl Fn(&Driver, usize) -> f64,
) -> Vec<f64> {
    let arc = Arc::new(net.clone());
    let router = LaneRouter::with_goals(arc, Vec::new());
    let (lights, mut gate, mut rng) = (Lights::default(), Gate::default(), GodotRng::new(1));
    let mut speeds = Vec::new();
    for k in 0..steps {
        let mut w = World {
            net,
            router: &router,
            lights: &lights,
            crosswalks,
            gate: &mut gate,
            rng: &mut rng,
            now_ms: (k as f64 * dt * 1000.0) as i64,
        };
        let gap = lead(d, k);
        d.update(dt, gap, &mut w);
        speeds.push(d.speed);
    }
    speeds
}

/// Closing up to a standing car: smooth braking (well below the hard limit), never
/// closer than the minimum gap, stopping a little behind it.
#[test]
fn follows_softly_and_keeps_the_gap() {
    let net = road(300.0);
    let mut d = Driver::idle(5);
    (d.cruise, d.factor, d.speed, d.next_piece) = (12.0, 1.0, 12.0, 1);
    let back = 150.0;
    let speeds = run(&net, &mut d, 60 * 30, 1.0 / 60.0, &[false], |d, _| {
        back - d.s - 0.5 * d.length
    });
    let gap = back - d.s - 0.5 * d.length;
    assert!(gap >= MIN_GAP - 1e-6, "gap {gap}");
    assert!(gap < MIN_GAP + 2.0, "stopped far behind: {gap}");
    let worst = speeds
        .windows(2)
        .map(|w| (w[1] - w[0]) * 60.0)
        .fold(0.0, f64::min);
    assert!(worst > -DECEL - 1e-6, "braked {worst}");
    assert!(d.speed < 0.05);
}

/// Pulling away when the car ahead leaves: after the reaction delay, gently.
#[test]
fn pulls_away_after_a_moment() {
    let net = road(300.0);
    let mut d = Driver::idle(9);
    (d.cruise, d.factor, d.next_piece) = (12.0, 1.0, 1);
    let react = crowd_traits::driver(9).react;
    let dt = 1.0 / 60.0;
    let speeds = run(&net, &mut d, 240, dt, &[false], |d, k| {
        let lead = if k < 30 {
            0.0
        } else {
            (k - 30) as f64 * dt * 6.0
        };
        // Standing just inside the wanted gap until the car ahead leaves.
        MIN_GAP + crowd_traits::driver(9).gap - 0.05 + lead - d.s
    });
    let first = speeds.iter().position(|&v| v > 0.01).unwrap() as f64 * dt;
    assert!(first >= 0.5 + react - 0.05, "pulled away after {first} s");
    let jump = speeds
        .windows(2)
        .map(|w| (w[1] - w[0]) / dt)
        .fold(0.0, f64::max);
    assert!(jump <= crowd_traits::driver(9).accel + 1e-6, "accel {jump}");
}

/// In the junction, people on the crossing just after it: wait before it.
#[test]
fn waits_in_the_junction_for_people_crossing() {
    let net = road(50.0);
    let mut d = Driver::idle(3);
    (d.piece, d.s, d.cruise, d.factor, d.speed, d.next_piece) = (1, 0.0, 8.0, 1.0, 6.0, 2);
    run(&net, &mut d, 60 * 8, 1.0 / 60.0, &[true], |_, _| {
        f64::INFINITY
    });
    assert_eq!(d.piece, 1, "drove into the people");
    assert!(d.s <= 12.0 - 0.5 * d.length - YIELD_BACK + 1e-6);
    run(&net, &mut d, 60 * 4, 1.0 / 60.0, &[false], |_, _| {
        f64::INFINITY
    });
    assert_eq!(d.piece, 2, "never drove on");
}
