use std::sync::Arc;

use super::super::car_damage::Damage;
use super::super::driver::Driver;
use super::super::follow::Follow;
use super::super::lanes::{Kind, LaneNet, Piece};
use super::super::rng::GodotRng;
use super::super::router::LaneRouter;
use super::super::traffic::TrafficSim;
use super::*;

const DT: f64 = 1.0 / 60.0;

#[test]
fn a_person_ahead_shortens_the_gap() {
    let mut g = vec![f32::INFINITY, f32::INFINITY];
    let pos = [[0.0, 0.0], [10.0, 0.0]];
    let head = [[0.0, 1.0], [0.0, 1.0]];
    gaps(&pos, &head, &[4.5, 4.5], &[[0.5, 12.0]], &mut g);
    assert!((g[0] - (12.0 - 2.25 - PERSON_ROOM)).abs() < 1e-4, "{g:?}");
    assert!(g[1].is_infinite(), "the other lane is not stopped: {g:?}");
}

#[test]
fn people_behind_or_beside_do_not_matter() {
    let mut g = vec![f32::INFINITY];
    let people = [[0.0, -5.0], [3.0, 4.0]];
    gaps(&[[0.0, 0.0]], &[[0.0, 1.0]], &[4.5], &people, &mut g);
    assert!(g[0].is_infinite());
}

/// One lane up +z at x = 0, one car on it at `at` with `speed`.
fn sim(at: f64, speed: f64) -> TrafficSim {
    let up = Piece::new(Kind::Lane, vec![[0.0, 0.0, 0.0], [0.0, 0.0, 400.0]], 13.0);
    let net = Arc::new(LaneNet { pieces: vec![up] });
    let router = LaneRouter::with_goals(net.clone(), Vec::new());
    let mut s = TrafficSim::new(net, router, GodotRng::new(1));
    let mut d = Driver::idle(0);
    (d.piece, d.s, d.speed, d.cruise) = (0, at, speed, 12.0);
    s.follow
        .push(Follow::at(d.position(&s.net), d.heading(&s.net)));
    s.drivers.push(d);
    s.moved.push(true);
    s.wrecks.push(None);
    s.damage.push(Damage::default());
    s.builds.push(Default::default());
    s
}

fn front(s: &TrafficSim) -> f32 {
    s.drivers[0].position(&s.net)[1] + 0.5 * s.drivers[0].length as f32
}

#[test]
fn cars_stop_for_someone_crossing_and_go_on_after() {
    let mut s = sim(10.0, 12.0);
    s.people = vec![[0.4, 70.0]];
    for _ in 0..(10.0 / DT) as usize {
        s.step(DT, &[], &[], 0);
        assert!(front(&s) < 70.0 - 0.6, "too close: front at {}", front(&s));
    }
    assert!(s.drivers[0].speed < 0.2, "stands: {}", s.drivers[0].speed);
    s.people.clear();
    for _ in 0..(4.0 / DT) as usize {
        s.step(DT, &[], &[], 0);
    }
    assert!(
        s.drivers[0].speed > 3.0,
        "drives on: {}",
        s.drivers[0].speed
    );
}

/// Heavier cars brake more softly (driving dynamics), but still in time.
#[test]
fn every_type_stops_for_a_person() {
    let types = [
        ("car_hatchback", [4.3, 1.8, 2.6, 1.5]),
        ("util_delivery_van", [6.0, 2.1, 3.7, 1.8]),
        ("bus_city_normal", [12.0, 2.55, 6.5, 2.1]),
    ];
    for (typ, size) in types {
        let mut s = sim(10.0, 12.0);
        s.drivers[0].length = size[0];
        s.set_build(0, typ, size);
        s.people = vec![[0.0, 60.0]];
        for _ in 0..(12.0 / DT) as usize {
            s.step(DT, &[], &[], 0);
            assert!(front(&s) < 60.0 - 0.4, "{typ}: front at {}", front(&s));
        }
        assert!(s.drivers[0].speed < 0.2, "{typ}: {}", s.drivers[0].speed);
        assert!(front(&s) > 50.0, "{typ} stops far too early: {}", front(&s));
    }
}

#[test]
fn poses_carry_position_facing_and_speed() {
    let s = sim(20.0, 8.0);
    let net = s.net.clone();
    let head: Vec<[f32; 2]> = s.drivers.iter().map(|d| d.heading(&net)).collect();
    let p = poses(&s.positions(&net), &head, &[8.0]);
    assert_eq!(p.len(), 5);
    assert!((p[1] - 20.0).abs() < 1e-3 && p[2].abs() < 1e-4 && (p[4] - 8.0).abs() < 1e-4);
}

/// Someone lies behind the middle of the car, between its bumpers: it does not drive on.
#[test]
fn a_car_does_not_drive_on_over_someone_lying_under_it() {
    let mut s = sim(50.0, 0.0);
    s.people = vec![[0.3, 49.2]];
    let from = front(&s);
    for _ in 0..(20.0 / DT) as usize {
        s.step(DT, &[], &[], 0);
    }
    assert!(front(&s) - from < 0.05, "moved {} m", front(&s) - from);
    s.people.clear();
    for _ in 0..(4.0 / DT) as usize {
        s.step(DT, &[], &[], 0);
    }
    assert!(front(&s) - from > 3.0, "drives on afterwards");
}

/// A quarter circle to the side: the straight look ahead misses who lies behind the bend.
#[test]
fn cars_stop_for_someone_lying_around_a_bend() {
    let (r, n) = (14.0f32, 24);
    let mut points: Vec<[f32; 3]> = vec![[0.0, 0.0, 0.0], [0.0, 0.0, 40.0]];
    for k in 1..=n {
        let a = k as f32 / n as f32 * std::f32::consts::FRAC_PI_2;
        points.push([r - r * a.cos(), 0.0, 40.0 + r * a.sin()]);
    }
    points.push([80.0, 0.0, 40.0 + r]);
    let bend = Piece::new(Kind::Lane, points, 13.0);
    let net = Arc::new(LaneNet { pieces: vec![bend] });
    let mut s = sim(5.0, 9.0);
    s.router = LaneRouter::with_goals(net.clone(), Vec::new());
    s.net = net;
    let body = [
        [r - 1.0, 40.0 + r - 0.4],
        [r - 0.2, 40.0 + r],
        [r + 0.6, 40.0 + r + 0.4],
    ];
    s.people = body.to_vec();
    let mut nearest = f32::INFINITY;
    for _ in 0..(14.0 / DT) as usize {
        s.step(DT, &[], &[], 0);
        let at = s.drivers[0].position(&s.net);
        for p in body {
            nearest = nearest.min((p[0] - at[0]).hypot(p[1] - at[1]));
        }
    }
    let half = 0.5 * s.drivers[0].length as f32;
    assert!(s.drivers[0].speed < 0.2, "stands: {}", s.drivers[0].speed);
    assert!(
        nearest > half + 0.5,
        "front {} m from the body",
        nearest - half
    );
}
