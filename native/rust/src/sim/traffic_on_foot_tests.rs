use std::sync::Arc;

use super::super::car_damage::Damage;
use super::super::driver::Driver;
use super::super::follow::Follow;
use super::super::lanes::{Kind, LaneNet, Piece};
use super::super::rng::GodotRng;
use super::super::router::LaneRouter;
use super::*;

const DT: f64 = 1.0 / 60.0;
const WIDTH: f32 = 0.9;

/// Cars on one lane up +z at x = 0, at `at`, all driving.
fn sim(at: &[f64]) -> TrafficSim {
    let up = Piece::new(Kind::Lane, vec![[0.0, 0.0, 0.0], [0.0, 0.0, 400.0]], 13.0);
    let net = Arc::new(LaneNet { pieces: vec![up] });
    let router = LaneRouter::with_goals(net.clone(), Vec::new());
    let mut s = TrafficSim::new(net, router, GodotRng::new(1));
    for (i, &at) in at.iter().enumerate() {
        let mut d = Driver::idle(i as i64);
        (d.piece, d.s, d.speed, d.cruise) = (0, at, 11.0, 12.0);
        s.follow
            .push(Follow::at(d.position(&s.net), d.heading(&s.net)));
        s.drivers.push(d);
        s.moved.push(true);
        s.wrecks.push(None);
        s.damage.push(Damage::default());
        s.builds.push(Default::default());
    }
    s
}

/// One step with the player at `p`; whether a car touches them.
fn step(s: &mut TrafficSim, p: [f32; 2]) -> bool {
    s.people.clear();
    set(s, &[p], DT as f32);
    s.step(DT, &[], &[], 0);
    s.drivers.iter().any(|d| {
        let (ahead, side) = local(d.position(&s.net), d.heading(&s.net), p);
        ahead.abs() < 0.5 * d.length as f32 + 0.3 && side.abs() < WIDTH + 0.3
    })
}

fn run(s: &mut TrafficSim, seconds: f64, at: impl Fn(f32) -> [f32; 2]) -> bool {
    (0..(seconds / DT) as usize).any(|k| step(s, at((k as f64 * DT) as f32)))
}

#[test]
fn cars_queue_honk_and_drive_around_who_stays() {
    let mut s = sim(&[40.0, 28.0]);
    assert!(!run(&mut s, 7.0, |_| [0.3, 80.0]), "nobody is touched");
    let speeds: Vec<f64> = s.drivers.iter().map(|d| d.speed).collect();
    assert!(speeds[0] < 0.1, "the first one stands: {speeds:?}");
    assert!(speeds[1] < 1.0, "the other one closes up: {speeds:?}");
    let mut honked = false;
    for _ in 0..(35.0 / DT) as usize {
        assert!(!step(&mut s, [0.3, 80.0]), "touched while driving around");
        honked |= s.signals.iter().any(|c| c.honk > 0.0);
    }
    let at: Vec<_> = s.drivers.iter().map(|d| (d.s, d.speed)).collect();
    assert!(honked, "{at:?}");
    assert!(
        s.drivers.iter().all(|d| d.s > 90.0),
        "both got past: {:?}",
        s.drivers.iter().map(|d| d.s).collect::<Vec<_>>()
    );
}

#[test]
fn cars_follow_slowly_who_walks_ahead_and_never_push() {
    let mut s = sim(&[20.0]);
    assert!(!run(&mut s, 40.0, |t| [0.2, 70.0 + 1.5 * t]));
}

#[test]
fn who_steps_out_in_time_is_not_touched() {
    let mut s = sim(&[20.0]);
    let out = |t: f32| [(4.0 - 1.5 * t).max(0.0), 60.0];
    assert!(!run(&mut s, 7.0, out));
}

/// Somebody who walks on while a car is beside them is not run over by its way back.
#[test]
fn walking_on_beside_a_passing_car() {
    let mut s = sim(&[20.0]);
    let mut left = (40.0 / DT) as usize;
    while s.drivers[0].nudge.abs() < 1.5 {
        assert!(!step(&mut s, [0.3, 80.0]));
        left -= 1;
        let d = &s.drivers[0];
        assert!(left > 0, "never drives around: s {} v {}", d.s, d.speed);
    }
    let from = s.drivers[0].s;
    assert!(!run(&mut s, 20.0, |t| [0.3, 80.0 + 1.0 * t]), "from {from}");
}
