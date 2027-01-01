use super::*;

/// A straight sidewalk along z with 1.5 m on either side, rising 3 m over 24 m.
fn way() -> (Graph, Walkway) {
    let graph = Graph {
        nodes: vec![[0.0, 0.0], [0.0, 12.0], [0.0, 24.0]],
        neighbors: vec![vec![1], vec![0, 2], vec![1]],
        crossings: Default::default(),
        sidewalk_y: 0.1,
    };
    let w = Walkway::new(&graph, vec![0.0, 1.5, 3.0], vec![1.5, 1.5, 0.75]);
    (graph, w)
}

#[test]
fn height_follows_the_street() {
    let (g, w) = way();
    let h = w.height_at(&g, [0.4, 6.0]).unwrap();
    assert!((h - 0.75).abs() < 1e-4, "{h}");
    let h = w.height_at(&g, [0.0, 18.0]).unwrap();
    assert!((h - 2.25).abs() < 1e-4, "{h}");
}

#[test]
fn points_off_the_sidewalk_are_pulled_back() {
    let (g, w) = way();
    assert_eq!(w.off_by(&g, [1.0, 6.0]), 0.0);
    assert!((w.off_by(&g, [3.0, 6.0]) - 1.5).abs() < 1e-4);
    let p = w.keep_on(&g, [3.0, 6.0]);
    assert!(
        (p[0] - 1.5).abs() < 1e-4 && (p[1] - 6.0).abs() < 1e-4,
        "{p:?}"
    );
    let inside = [-0.5, 3.0];
    assert_eq!(w.keep_on(&g, inside), inside);
}

#[test]
fn narrow_sidewalk_gives_less_side_room() {
    let (_, w) = way();
    assert!((w.side_room(0, 1) - super::MAX_SIDE).abs() < 1e-4);
    assert!((w.side_room(1, 2) - (0.75 - BODY_HALF)).abs() < 1e-4);
    assert_eq!(Walkway::default().side_room(0, 1), super::MAX_SIDE);
}

#[test]
fn walkers_stand_on_the_slope() {
    let (g, _) = way();
    let mut c = Crowd::new(g, super::super::rng::GodotRng::new(3));
    c.set_way(vec![0.0, 1.5, 3.0], vec![1.5, 1.5, 1.5]);
    c.add(0, 1.4, 0);
    for _ in 0..600 {
        c.step(1.0 / 60.0, &[0]);
        let w = &c.walkers[0];
        let ground = c.base(w.pos) + g_lift(&c, w.state);
        assert!(
            (w.ground_y - ground).abs() < 0.08,
            "feet at {} over ground {} at {:?}",
            w.ground_y,
            ground,
            w.pos
        );
    }
}

fn g_lift(c: &Crowd, s: State) -> f64 {
    if s == State::Cross {
        0.0
    } else {
        c.graph.sidewalk_y
    }
}

const DT: f64 = 1.0 / 60.0;

fn shown(c: &Crowd, i: usize) -> [f32; 2] {
    let o = super::super::crowd_social::offset(c, i);
    let p = c.walkers[i].pos;
    [p[0] + o[0], p[1] + o[1]]
}

/// A ring road's sidewalk (no crossings), `half` m wide to either side, with `n` people.
fn ring(half: f32, n: i64) -> Crowd {
    let nodes: Vec<[f32; 2]> = (0..16)
        .map(|k| {
            let a = k as f32 / 16.0 * std::f32::consts::TAU;
            [a.cos() * 30.0, a.sin() * 30.0]
        })
        .collect();
    let neighbors = (0..16).map(|k| vec![(k + 15) % 16, (k + 1) % 16]).collect();
    let g = Graph {
        nodes,
        neighbors,
        crossings: Default::default(),
        sidewalk_y: 0.1,
    };
    let mut c = Crowd::new(g, super::super::rng::GodotRng::new(11));
    c.set_way(Vec::new(), vec![half; 16]);
    for id in 0..n {
        c.add(id, 1.2 + 0.05 * (id % 7) as f64, (id % 16) as i32);
    }
    c
}

/// Point 1: whatever happens between people, they stay on the sidewalk, narrow or wide.
#[test]
fn a_crowd_keeps_to_the_sidewalk() {
    for half in [0.75, 1.5] {
        let mut c = ring(half, 40);
        for i in [2, 9, 17] {
            c.follow(i, i - 1, [0.7, 0.0]);
        }
        for k in 0..(60.0 / DT) as usize {
            c.step(DT, &[]);
            if k % 10 != 0 {
                continue;
            }
            for i in 0..c.walkers.len() {
                let off = c.way.off_by(&c.graph, shown(&c, i));
                assert!(off < 0.05, "person {i} is {off} m off a {half} m band");
            }
        }
    }
}

/// Nobody runs onto the road to gawk or to get away.
#[test]
fn running_off_ends_on_the_sidewalk() {
    let mut c = ring(1.5, 6);
    let p = c.walkers[0].pos;
    super::super::crowd_react::run_off(&mut c, 0, [p[0] * 0.8, p[1] * 0.8]);
    let spot = c.walkers[0].stop.as_ref().unwrap().spot;
    assert!(c.way.off_by(&c.graph, spot) < 0.01, "{spot:?}");
}

/// Point 7: two people walking next to each other do not shake: the sideways movement
/// seldom turns round, and they are not in each other's space.
#[test]
fn side_by_side_without_trembling() {
    let g = Graph {
        nodes: vec![[0.0, 0.0], [0.0, 200.0]],
        neighbors: vec![vec![1], vec![0]],
        crossings: Default::default(),
        sidewalk_y: 0.1,
    };
    for (a, b) in [(1, 2), (3, 8), (5, 6), (10, 21)] {
        let mut c = Crowd::new(
            Graph {
                nodes: g.nodes.clone(),
                neighbors: g.neighbors.clone(),
                ..Default::default()
            },
            super::super::rng::GodotRng::new(4),
        );
        c.set_way(Vec::new(), vec![1.5; 2]);
        c.add(a, 1.3, 0);
        c.add(b, 1.3, 0);
        for w in &mut c.walkers {
            w.speed = 1.3;
        }
        c.walkers[1].pos = [0.0, 0.25];
        let mut turns = 0;
        let mut last = [0.0f32; 2];
        let mut was = [shown(&c, 0)[0], shown(&c, 1)[0]];
        for k in 0..(40.0 / DT) as usize {
            c.step(DT, &[]);
            for i in 0..2 {
                let x = shown(&c, i)[0];
                let v = x - was[i];
                was[i] = x;
                // Only movements one can see (more than 0.5 mm per frame) count.
                if k > 300 && v.abs() > 5e-4 {
                    turns += (v * last[i] < 0.0) as i32;
                    last[i] = v;
                }
            }
        }
        let (p, q) = (shown(&c, 0), shown(&c, 1));
        let d = (p[0] - q[0]).hypot(p[1] - q[1]);
        assert!(turns <= 6, "{a}/{b}: {turns} reversals");
        assert!(d > 0.55, "{a}/{b}: {d} m apart");
    }
}

/// Point 6: people pass a parked car reaching onto the sidewalk with room to spare.
#[test]
fn a_parked_car_is_passed_with_room() {
    let g = Graph {
        nodes: vec![[0.0, 0.0], [0.0, 80.0]],
        neighbors: vec![vec![1], vec![0]],
        ..Default::default()
    };
    let mut c = Crowd::new(g, super::super::rng::GodotRng::new(4));
    c.set_way(Vec::new(), vec![1.5; 2]);
    // 8 m street: the car's middle is 0.1 m beyond the edge, the walking line 1.8 m.
    let pts = super::super::crowd_cars::edge_points([[1.7, 40.0, 0.0]].into_iter());
    c.cars = super::super::crowd_dogs::Posts::new(pts);
    for id in 0..5 {
        c.add(id, 1.3, 0);
        c.walkers[id as usize].pos = [0.0, 2.0 * id as f32];
    }
    c.follow(2, 1, [0.7, 0.0]);
    let mut closest = f32::MAX;
    for _ in 0..(50.0 / DT) as usize {
        c.step(DT, &[]);
        for i in 0..5 {
            let p = shown(&c, i);
            if (p[1] - 40.0).abs() < 2.2 {
                closest = closest.min(1.7 - 0.95 - p[0]);
            }
        }
    }
    assert!(closest > 0.15 && closest < 5.0, "{closest} m to the car");
}

/// Whoever joins a leader stands at the leader's height at once, wherever they were before.
#[test]
fn a_companion_starts_at_the_height_of_the_leader() {
    let g = Graph {
        nodes: vec![[0.0, 0.0], [0.0, 80.0]],
        neighbors: vec![vec![1], vec![0]],
        ..Default::default()
    };
    let mut c = Crowd::new(g, super::super::rng::GodotRng::new(4));
    c.set_way(vec![0.0, 14.0], vec![1.5; 2]);
    c.add(0, 1.3, 0);
    c.add(1, 1.3, 1);
    assert!((c.walkers[1].ground_y - c.walkers[0].ground_y).abs() > 10.0);
    c.follow(1, 0, [0.7, 0.0]);
    let gap = c.walkers[1].ground_y - c.walkers[0].ground_y;
    assert!(gap.abs() < 0.1, "{gap} m");
}

/// A house reaches out to 0.5 m beside the walking line; another one has a passage.
#[test]
fn nobody_steps_aside_into_a_house() {
    let mut walls = super::super::walls::Walls::default();
    let house = [[30.5, -4.0], [38.0, -4.0], [38.0, 4.0], [30.5, 4.0]];
    walls.add(&house);
    let mut c = ring(1.5, 40);
    c.walls = walls.clone();
    for _ in 0..(60.0 / DT) as usize {
        c.step(DT, &[0; 40]);
        for i in 0..c.walkers.len() {
            let p = shown(&c, i);
            assert!(!walls.inside(p), "person {i} in the house at {p:?}");
        }
    }
    let (g, mut w) = way();
    let mut passage = super::super::walls::Walls::default();
    passage.add(&[[-5.0, -2.0], [5.0, -2.0], [5.0, 30.0], [-5.0, 30.0]]);
    w.squeeze(&g, &passage);
    assert_eq!(w.off_by(&g, [1.0, 6.0]), 0.0, "a passage stays as wide");
}
