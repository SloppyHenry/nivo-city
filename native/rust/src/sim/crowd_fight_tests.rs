use super::super::crowd::{Crowd, Graph};
use super::super::rng::GodotRng;
use super::*;

const DT: f64 = 1.0 / 60.0;

fn crowd() -> Crowd {
    let graph = Graph {
        nodes: vec![[0.0, 0.0], [0.0, 60.0]],
        neighbors: vec![vec![1], vec![0]],
        crossings: Default::default(),
        sidewalk_y: 0.1,
    };
    let mut c = Crowd::new(graph, GodotRng::new(5));
    c.add(3, 1.3, 0);
    c
}

fn spot(c: &Crowd) -> [f32; 2] {
    let o = offset(c, 0);
    [c.walkers[0].pos[0] + o[0], c.walkers[0].pos[1] + o[1]]
}

/// The player hits person 0 from one metre away, looking at them.
fn hit(c: &mut Crowd, blow: Blow) -> i64 {
    let p = spot(c);
    strike(c, [p[0] - 1.0, p[1]], [1.0, 0.0], blow)
}

fn run(c: &mut Crowd, seconds: f64) {
    for _ in 0..(seconds / DT) as usize {
        c.step(DT, &[0]);
    }
}

#[test]
fn a_shove_makes_people_stagger_away_and_walk_on() {
    let mut c = crowd();
    let before = spot(&c);
    assert_eq!(hit(&mut c, SHOVE), STAGGERED);
    run(&mut c, 0.6);
    assert!(spot(&c)[0] - before[0] > 1.0, "{:?}", spot(&c));
    run(&mut c, 12.0);
    assert!(!c.walkers[0].hit.holds(), "back on their way");
}

#[test]
fn punches_knock_out_and_everybody_gets_up_again() {
    let mut c = crowd();
    let mut results = Vec::new();
    for _ in 0..4 {
        results.push(hit(&mut c, PUNCH));
        if results.last() == Some(&KNOCKED_OUT) {
            break;
        }
        run(&mut c, 0.5);
    }
    assert!((2..=3).contains(&results.len()), "{results:?}");
    assert_eq!(results.last(), Some(&KNOCKED_OUT));
    run(&mut c, 1.5);
    assert_eq!(c.walkers[0].hit.code(), 2);
    assert_eq!(hit(&mut c, PUNCH), MISSED, "nobody lying is hit");
    run(&mut c, 30.0);
    assert!(!c.walkers[0].hit.holds(), "up and walking again");
}

#[test]
fn nobody_behind_or_far_away_is_hit() {
    let mut c = crowd();
    let p = spot(&c);
    assert_eq!(
        strike(&mut c, [p[0] - 1.0, p[1]], [-1.0, 0.0], PUNCH),
        MISSED
    );
    assert_eq!(
        strike(&mut c, [p[0] - 3.0, p[1]], [1.0, 0.0], PUNCH),
        MISSED
    );
}
