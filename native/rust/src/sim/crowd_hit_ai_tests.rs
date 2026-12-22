//! People and the AI cars: they brake, so people only jump if one cannot stop any more,
//! and an AI car never knocks anyone out.

use super::super::crowd::{Crowd, Graph};
use super::super::rng::GodotRng;
use super::*;

fn crowd(oblivious: bool) -> Crowd {
    let id = (0..)
        .find(|&id| (chance(id, 1) < OBLIVIOUS) == oblivious)
        .unwrap();
    let graph = Graph {
        nodes: vec![[0.0, 0.0], [200.0, 0.0]],
        neighbors: vec![vec![1], vec![0]],
        crossings: Default::default(),
        sidewalk_y: 0.15,
    };
    let mut c = Crowd::new(graph, GodotRng::new(7));
    c.add(id, 0.0, 0);
    c.walkers[0].pos = [0.0, 0.0];
    c
}

/// An AI car up the z axis from `from`, slowing by `brake` (m/s²); phases seen.
fn drive(c: &mut Crowd, from: f32, speed: f32, brake: f32, seconds: f32) -> Vec<u8> {
    let dt = 1.0 / 60.0;
    let (mut z, mut v) = (from, speed);
    let mut seen = Vec::new();
    for _ in 0..(seconds * 60.0) as usize {
        c.traffic = vec![Car {
            at: [0.0, z],
            yaw: 0.0,
            vel: [0.0, v],
        }];
        step(c, dt as f64, &[true]);
        seen.push(c.walkers[0].hit.code());
        z += v * dt;
        v = (v - brake * dt).max(0.0);
    }
    seen
}

#[test]
fn a_car_that_cannot_stop_makes_people_jump() {
    let mut c = crowd(false);
    let seen = drive(&mut c, -9.0, 12.0, 0.0, 1.5);
    assert!(seen.contains(&1), "{seen:?}");
    assert!(!seen.contains(&2));
    assert_eq!(c.knocked, 0);
}

#[test]
fn a_braking_car_is_no_threat() {
    let mut c = crowd(false);
    // 8 m/s, 3 m/s²: stands still about 10.7 m on, well before the person.
    let seen = drive(&mut c, -16.0, 8.0, 3.0, 4.0);
    assert!(seen.iter().all(|&s| s == 0), "{seen:?}");
}

#[test]
fn an_ai_car_never_knocks_anyone_out() {
    let mut c = crowd(true);
    let seen = drive(&mut c, -6.0, 14.0, 0.0, 1.0);
    assert!(!seen.contains(&2), "{seen:?}");
    assert_eq!(c.knocked, 0);
}
