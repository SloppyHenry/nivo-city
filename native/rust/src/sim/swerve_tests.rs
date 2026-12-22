use std::sync::Arc;

use super::super::car_damage::Damage;
use super::super::follow::Follow;
use super::super::lanes::Piece;
use super::super::rng::GodotRng;
use super::super::router::LaneRouter;
use super::super::traffic::TrafficSim;
use super::*;

const DT: f64 = 1.0 / 60.0;

/// Two-lane road: piece 0 drives +z at x = 0, piece 1 comes back (-z) at x = +3.2 (the
/// oncoming lane lies on the left, the kerb at x = -1.6).
fn sim(parked: &[[f32; 2]]) -> TrafficSim {
    let up = Piece::new(Kind::Lane, vec![[0.0, 0.0, 0.0], [0.0, 0.0, 400.0]], 13.0);
    let down = Piece::new(Kind::Lane, vec![[3.2, 0.0, 400.0], [3.2, 0.0, 0.0]], 13.0);
    let net = Arc::new(LaneNet {
        pieces: vec![up, down],
    });
    let router = LaneRouter::with_goals(net.clone(), Vec::new());
    let mut s = TrafficSim::new(net, router, GodotRng::new(1));
    s.parked = Parked::new(parked);
    s
}

fn add(s: &mut TrafficSim, piece: i32, at: f64, speed: f64) -> usize {
    let mut d = Driver::idle(s.drivers.len() as i64);
    (d.piece, d.s, d.speed, d.cruise) = (piece, at, speed, 10.0);
    let c = d.position(&s.net);
    s.follow.push(Follow::at(c, d.heading(&s.net)));
    s.drivers.push(d);
    s.moved.push(true);
    s.wrecks.push(None);
    s.damage.push(Damage::default());
    s.builds.push(Default::default());
    s.drivers.len() - 1
}

fn z(s: &TrafficSim, i: usize) -> f32 {
    s.drivers[i].position(&s.net)[1]
}

fn dist(s: &TrafficSim, i: usize, j: usize) -> f32 {
    let (a, b) = (s.drivers[i].position(&s.net), s.drivers[j].position(&s.net));
    ((a[0] - b[0]).powi(2) + (a[1] - b[1]).powi(2)).sqrt()
}

#[test]
fn parked_car_reaching_in_is_passed_softly() {
    let mut s = sim(&[[-1.2, 60.0]]);
    add(&mut s, 0, 10.0, 10.0);
    let (mut slowest, mut widest, mut jump) = (f64::MAX, 0.0_f64, 0.0_f64);
    let mut last = 0.0;
    for _ in 0..(9.0 / DT) as usize {
        s.step(DT, &[], &[], 0);
        let d = &s.drivers[0];
        slowest = slowest.min(d.speed);
        widest = widest.max(d.nudge.abs());
        jump = jump.max((d.nudge - last).abs());
        last = d.nudge;
    }
    assert!(z(&s, 0) > 80.0, "passed: {}", z(&s, 0));
    assert!(slowest > 5.0, "no stop: {slowest}");
    assert!(widest > 0.6 && widest <= SMALL as f64 + 1e-3, "{widest}");
    assert!(jump < 0.03, "smooth: {jump}");
    assert!(
        s.drivers[0].nudge.abs() < 0.05,
        "back: {}",
        s.drivers[0].nudge
    );
}

#[test]
fn parked_car_at_the_kerb_needs_no_swerve() {
    let mut s = sim(&[[-2.4, 60.0]]);
    add(&mut s, 0, 10.0, 10.0);
    for _ in 0..(6.0 / DT) as usize {
        s.step(DT, &[], &[], 0);
        assert!(s.drivers[0].nudge.abs() < 1e-6);
    }
}

#[test]
fn blocked_lane_waits_for_oncoming_then_pulls_out() {
    let mut s = sim(&[[0.0, 60.0]]);
    let a = add(&mut s, 0, 30.0, 8.0);
    // Oncoming car at z = 120 coming down.
    let b = add(&mut s, 1, 280.0, 10.0);
    let (mut out_before_b_passed, mut b_passed) = (false, false);
    let mut closest = f32::MAX;
    for _ in 0..(25.0 / DT) as usize {
        s.step(DT, &[], &[], 0);
        b_passed |= z(&s, b) < z(&s, a) - CAR_LENGTH as f32;
        if !b_passed && s.drivers[a].nudge.abs() > SMALL as f64 {
            out_before_b_passed = true;
        }
        if !b_passed {
            closest = closest.min(dist(&s, a, b));
        }
    }
    assert!(!out_before_b_passed, "pulled out into oncoming");
    assert!(closest > 2.8, "too close: {closest}");
    assert!(z(&s, a) > 75.0, "passed the obstacle: {}", z(&s, a));
}

#[test]
fn two_blocked_cars_let_each_other_pass() {
    let mut s = sim(&[[0.0, 60.0], [3.2, 90.0]]);
    let a = add(&mut s, 0, 35.0, 8.0);
    let b = add(&mut s, 1, 285.0, 8.0);
    let mut closest = f32::MAX;
    let (mut a_done, mut b_done) = (false, false);
    for _ in 0..(40.0 / DT) as usize {
        s.step(DT, &[], &[], 0);
        closest = closest.min(dist(&s, a, b));
        a_done |= z(&s, a) > 75.0;
        b_done |= z(&s, b) < 45.0;
        if a_done && b_done {
            break;
        }
    }
    assert!(closest > 2.8, "too close: {closest}");
    assert!(a_done && b_done, "a {} b {}", z(&s, a), z(&s, b));
}
