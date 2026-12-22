//! Tests of [`super`] (crowd_walker.rs).

use super::super::crowd::Crowd;
use super::*;
use std::collections::{HashMap, HashSet};

/// A street 22 m wide: too wide for the 12 s green at normal pace.
#[test]
fn wide_street_is_crossed_not_waited_at_forever() {
    let graph = Graph {
        nodes: vec![[0.0, 0.0], [22.0, 0.0]],
        neighbors: vec![vec![1], vec![0]],
        crossings: HashMap::from([((0, 1), 0)]),
        sidewalk_y: 0.15,
    };
    let mut crowd = Crowd::new(graph, GodotRng::new(7));
    crowd.cw = Crosswalks {
        intersection: vec![0],
        road_axis: vec![0],
        occupants: vec![HashSet::new()],
        ..Default::default()
    };
    crowd.lights = PedLights {
        flash: 4.0,
        times: vec![0.0],
        ..Default::default()
    };
    crowd.add(0, 1.3, 0);
    assert_eq!(crowd.walkers[0].state, State::Wait);
    let t = crowd.lights.timing;
    let cycle = 2.0 * (t.green + t.yellow + t.all_red);
    let dt = 0.05;
    let mut time = 0.0;
    while time < 2.0 * cycle && crowd.walkers[0].current != 1 {
        crowd.lights.times[0] = time % cycle;
        crowd.step(dt, &[]);
        time += dt;
    }
    assert_eq!(
        crowd.walkers[0].current, 1,
        "still at the kerb after two cycles"
    );
}
