use super::super::crowd::Graph;
use super::super::crowd_dogs::Dog;
use super::super::crowd_hit::{Car, REACH as CAR};
use super::super::rng::GodotRng;
use super::*;

const DT: f64 = 1.0 / 60.0;
/// Top of the quay, where the water begins (x) and how wide it is.
const QUAY: f32 = 1.5;
const EDGE: f32 = 2.0;
const WIDE: f32 = 40.0;

/// A pavement along z at x = 0, water of 4 m depth from x = [`EDGE`] on; stairs of low land from
/// z = 20 on. `high`: how high the quay is over the water.
fn quay(id: i64, high: f32) -> Crowd {
    let nodes = (0..11).map(|k| [0.0, k as f32 * 20.0 - 100.0]).collect();
    let neighbors = (0..11i32)
        .map(|k| [k - 1, k + 1].into_iter().filter(|n| (0..11).contains(n)))
        .map(|n| n.collect())
        .collect();
    let graph = Graph {
        nodes,
        neighbors,
        crossings: Default::default(),
        sidewalk_y: 0.0,
    };
    let mut c = Crowd::new(graph, GodotRng::new(7));
    c.set_way(vec![high; 11], vec![1.5; 11]);
    c.add(id, 1.3, 5);
    c.walkers[0].pos = [0.0, 0.0];
    c.water = Some(Box::new(move |p: [f32; 2]| {
        let wet = p[0] > EDGE && p[0] < EDGE + WIDE;
        Sample {
            level: if wet { 0.0 } else { f32::NAN },
            bed: if wet {
                -4.0
            } else if p[1] > 20.0 {
                0.4
            } else {
                high
            },
            flow: if wet { (0.0, 0.3) } else { (0.0, 0.0) },
        }
    }));
    c
}

/// A car drives into the person towards the water.
fn ram(c: &mut Crowd, speed: f32) {
    for k in 0..8 {
        c.car = Some(Car {
            at: [-CAR[1] - 0.5 + speed * DT as f32 * k as f32, 0.0],
            yaw: std::f32::consts::FRAC_PI_2,
            vel: [speed, 0.0],
        });
        c.step(DT, &[]);
    }
    c.car = None;
}

/// Codes shown in the order they come, until the person is free again.
fn watch(c: &mut Crowd, secs: f32) -> Vec<u8> {
    let mut seen = vec![];
    let mut last = [f32::NAN; 3];
    for _ in 0..(secs as f64 / DT) as usize {
        c.step(DT, &[]);
        let w = &c.walkers[0];
        let h = w.hit;
        let code = if h.phase == Phase::Water {
            h.wet.code()
        } else {
            h.code()
        };
        if seen.last() != Some(&code) {
            seen.push(code);
        }
        if h.holds() {
            let now = [h.at[0], w.ground_y as f32 + h.lift, h.at[1]];
            let far = (0..3).map(|k| (now[k] - last[k]).abs()).fold(0.0, f32::max);
            assert!(far < 0.4 || last[0].is_nan(), "jumps {last:?} {now:?}");
            last = now;
        } else {
            break;
        }
    }
    seen
}

#[test]
fn thrown_off_the_quay_swims_ashore_and_walks_on() {
    for id in 0..12 {
        let mut c = quay(id, QUAY);
        ram(&mut c, 14.0);
        let seen = watch(&mut c, 120.0);
        let i = seen.iter().position(|s| *s == FALL).expect("falls in");
        assert_eq!(seen[i..], [FALL, SWIM, ASHORE, 3, 0], "person {id}");
        let w = &c.walkers[0];
        assert!(w.pos[0] < EDGE && !w.hit.wet.ashore, "{:?}", w.pos);
        for _ in 0..600 {
            c.step(DT, &[]);
        }
        assert!(gap(c.walkers[0].pos, w_start(&c)) > 1.0, "walks on");
    }
}

/// Node the person started the walk from.
fn w_start(c: &Crowd) -> [f32; 2] {
    c.graph.nodes[c.walkers[0].current.max(0) as usize]
}

#[test]
fn goes_under_and_comes_up() {
    let mut c = quay(3, QUAY);
    ram(&mut c, 14.0);
    let (mut low, mut top) = (f32::MAX, 0.0f32);
    for _ in 0..360 {
        c.step(DT, &[]);
        let h = c.walkers[0].hit;
        if h.phase == Phase::Water {
            low = low.min(h.wet.y);
            top = h.wet.y;
        }
    }
    assert!((-4.0..-1.3).contains(&low), "under: {low}");
    assert!(top > -1.0, "up again: {top}");
}

#[test]
fn a_high_wall_is_left_for_the_low_shore_or_a_ladder() {
    let here = |c: &Crowd| {
        let (at, mut s) = ([4.0, 5.0], Search::default());
        let water = c.water.as_ref().unwrap()(at);
        (0..RAYS)
            .find_map(|_| look(c, &mut s, at, [0.0, 0.0], water))
            .unwrap()
    };
    let mut c = quay(1, 6.0);
    // A narrow pavement, so the low land beside it counts.
    c.set_way(vec![6.0; 11], vec![1.0; 11]);
    assert!(here(&c).land[1] > 19.0, "low shore: {:?}", here(&c));
    c.exits.push([EDGE, -2.0, 7.0]);
    let e = here(&c);
    assert!(
        (e.land[1] + 2.0).abs() < 1.5 && e.edge == 6.0,
        "ladder: {e:?}"
    );
    let low = here(&quay(1, QUAY));
    assert!((low.land[1] - 5.0).abs() < 1.0, "straight ahead: {low:?}");
}

#[test]
fn the_railing_of_a_bridge_holds() {
    let mut c = quay(1, 5.0);
    // Everything around the pavement is water: it is a bridge.
    c.water = Some(Box::new(|_| Sample {
        level: 0.0,
        bed: -4.0,
        flow: (0.0, 0.0),
    }));
    let mut h = c.walkers[0].hit;
    h.jump([0.0, 0.0], [3.0, 0.0], 0, &c.walls);
    h.at = [1.6, 0.0];
    enter(&c, 0, &mut h, [1.4, 0.0]);
    assert!(h.phase != Phase::Water && h.at == [1.4, 0.0], "{h:?}");
    h.at = [1.6, 0.0];
    h.lift = 0.6;
    enter(&c, 0, &mut h, [1.4, 0.0]);
    assert_eq!(h.phase, Phase::Water, "thrown over it");
}

#[test]
fn the_dog_comes_along() {
    let mut c = quay(2, QUAY);
    c.walkers[0].dog = Some(Dog::new());
    ram(&mut c, 14.0);
    let mut wet = 0;
    for _ in 0..1200 {
        c.step(DT, &[]);
        let d = c.walkers[0].dog.as_ref().unwrap().pos;
        let w = &c.walkers[0];
        if w.hit.phase == Phase::Water {
            wet += i32::from(d[0] > EDGE);
            assert!(gap(d, w.hit.at) < 2.5, "on the leash");
        }
    }
    assert!(wet > 60, "swims too: {wet}");
}

#[test]
fn nobody_in_the_water_stops_the_cars() {
    let mut c = quay(3, QUAY);
    ram(&mut c, 14.0);
    for _ in 0..150 {
        c.step(DT, &[]);
    }
    assert_eq!(c.walkers[0].hit.phase, Phase::Water);
    assert!(c.road_people().is_empty());
}
