use super::grid::{CAR_HALF, Figure, Solid, Solids, V2};
use super::shapes::{Piece, slice};

const F: Figure = Figure {
    wall: 0.4,
    thing: 0.3,
};
const DT: f32 = 1.0 / 60.0;

fn post(at: V2, r: f32) -> Solid {
    Solid {
        at,
        yaw: 0.0,
        half: [r, 0.0],
        y: [0.0; 2],
        top: 4.0,
    }
}

fn block(at: V2, yaw: f32, half: V2) -> Solid {
    Solid {
        at,
        yaw,
        half,
        y: [0.0; 2],
        top: 1.0,
    }
}

fn with(things: &[Solid]) -> Solids {
    let mut s = Solids::default();
    things.iter().for_each(|t| s.add(*t));
    s
}

/// Walks `seconds` at 5 m/s from `from` in direction `dir`; checks that nothing is entered.
fn run(s: &Solids, from: V2, dir: V2, seconds: f32, cars: &[Solid]) -> V2 {
    let mut p = from;
    for _ in 0..(seconds / DT) as usize {
        p = s.walk(
            p,
            [p[0] + dir[0] * 5.0 * DT, p[1] + dir[1] * 5.0 * DT],
            0.0,
            F,
            cars,
        );
        let depth = s.deepest(p, 0.0, F, cars).map_or(0.0, |t| t.depth);
        assert!(depth < 0.02, "inside something at {p:?}: {depth}");
    }
    p
}

fn cube(lo: [f32; 3], hi: [f32; 3]) -> Vec<[f32; 3]> {
    let v = |i: usize| [0, 1, 2].map(|k| if i >> k & 1 == 1 { hi[k] } else { lo[k] });
    [
        [0, 1, 3, 2],
        [4, 5, 7, 6],
        [0, 1, 5, 4],
        [2, 3, 7, 6],
        [0, 2, 6, 4],
        [1, 3, 7, 5],
    ]
    .iter()
    .flat_map(|q| [q[0], q[1], q[2], q[0], q[2], q[3]].map(v))
    .collect()
}

#[test]
fn a_lamp_becomes_one_circle_and_its_arm_does_not_count() {
    let mut m = cube([-0.1, 0.0, 1.3], [0.1, 5.0, 1.5]);
    m.extend(cube([-0.1, 4.8, -1.5], [0.1, 5.0, 1.5]));
    let (p, _) = slice(&m, 0.35, 1.5);
    assert_eq!(p.len(), 1);
    assert_eq!(p[0].half[1], 0.0);
    assert!(
        (p[0].half[0] - 0.1).abs() < 1e-3 && (p[0].at[1] - 1.4).abs() < 1e-3,
        "{p:?}"
    );
}

#[test]
fn a_shelter_keeps_its_open_front() {
    let mut m = cube([-2.0, 0.0, 0.6], [2.0, 2.5, 0.7]);
    m.extend(cube([-2.0, 0.0, -0.6], [-1.9, 2.5, 0.7]));
    m.extend(cube([-2.0, 2.4, -0.7], [2.0, 2.5, 0.7]));
    let (p, _) = slice(&m, 0.35, 1.5);
    let mut s = Solids::default();
    s.add_model(&p, [0.0; 2], 0.0, 0.0, [1.0; 2], 2.5);
    assert!(s.free([0.0, 0.0], 0.0, F, &[]), "{p:?}");
    assert!(!s.free([0.0, 0.6], 0.0, F, &[]));
}

#[test]
fn a_hollow_box_is_solid_all_through() {
    let (p, top) = slice(&cube([-1.0, 0.0, -2.0], [1.0, 1.2, 2.0]), 0.35, 1.5);
    assert_eq!(
        p,
        vec![Piece {
            at: [0.0, 0.0],
            half: [1.0, 2.0]
        }]
    );
    assert_eq!(top, 1.2);
}

#[test]
fn nothing_at_body_height_means_no_obstacle() {
    assert!(
        slice(&cube([-1.0, 0.0, -1.0], [1.0, 0.1, 1.0]), 0.35, 1.5)
            .0
            .is_empty()
    );
}

#[test]
fn models_turn_and_mirror_with_their_transform() {
    let mut s = Solids::default();
    let p = [Piece {
        at: [1.0, 0.0],
        half: [0.2, 0.0],
    }];
    s.add_model(
        &p,
        [10.0, 0.0],
        0.0,
        std::f32::consts::FRAC_PI_2,
        [1.0; 2],
        3.0,
    );
    s.add_model(&p, [20.0, 0.0], 0.0, 0.0, [-1.0, 1.0], 3.0);
    assert!((s.things[0].at[0] - 10.0).abs() < 1e-5 && (s.things[0].at[1] + 1.0).abs() < 1e-5);
    assert_eq!(s.things[1].at, [19.0, 0.0]);
}

#[test]
fn walks_around_a_post_met_head_on() {
    let s = with(&[post([0.0, 3.0], 0.15)]);
    let p = run(&s, [0.0, 0.0], [0.0, 1.0], 2.0, &[]);
    assert!(p[1] > 5.0, "{p:?}");
}

#[test]
fn slides_along_a_bench_and_stops_square_to_it() {
    let s = with(&[block([0.0, 3.0], 0.0, [1.5, 0.3])]);
    let p = run(&s, [0.0, 0.0], [0.0, 1.0], 2.0, &[]);
    assert!((p[1] - 2.4).abs() < 0.03, "{p:?}");
    let k = std::f32::consts::FRAC_1_SQRT_2;
    let p = run(&s, [0.0, 0.0], [k, k], 2.0, &[]);
    assert!(p[1] > 5.0, "past the end: {p:?}");
}

#[test]
fn a_car_stops_the_figure_at_every_angle() {
    let s = Solids::default();
    for yaw in [0.0, 0.4, 1.57, 2.6] {
        let car = [Solid::car([0.0, 4.0], yaw)];
        run(&s, [0.0, 0.0], [0.0, 1.0], 2.0, &car);
    }
    let p = run(
        &s,
        [0.0, 0.0],
        [0.0, 1.0],
        2.0,
        &[Solid::car([0.0, 4.0], 1.57)],
    );
    assert!((p[1] - (4.0 - CAR_HALF[0] - 0.3)).abs() < 0.05, "{p:?}");
}

#[test]
fn does_not_slip_through_between_car_and_wall() {
    let mut s = Solids::default();
    s.walls
        .add(&[[1.5, -5.0], [9.0, -5.0], [9.0, 9.0], [1.5, 9.0]]);
    let car = [Solid::car([0.0, 4.0], 0.0)];
    let p = run(&s, [1.0, 0.0], [0.0, 1.0], 2.0, &car);
    assert!(p[1] < 2.2, "{p:?}");
    let back = run(&s, p, [0.0, -1.0], 1.0, &car);
    assert!(back[1] < p[1] - 3.0, "free to turn back: {back:?}");
}

#[test]
fn whoever_is_wedged_in_can_leave() {
    let s = with(&[
        block([0.0, 0.0], 0.0, [3.0, 0.2]),
        block([0.0, 0.5], 0.0, [3.0, 0.2]),
    ]);
    let mut p = [0.0, 0.25];
    for _ in 0..120 {
        p = s.walk(p, [p[0], p[1] + 5.0 * DT], 0.0, F, &[]);
    }
    assert!(s.free(p, 0.0, F, &[]) && s.open(p, 0.0, F, &[]), "{p:?}");
}

#[test]
fn a_bridge_railing_blocks_only_on_the_bridge() {
    let mut s = Solids::default();
    s.add_line(&[[0.0, 6.0, -20.0], [0.0, 8.0, 20.0]], 0.1, 1.15);
    let up = s.walk([-1.0, 10.0], [1.0, 10.0], 7.5, F, &[]);
    assert!(up[0] < -0.3, "{up:?}");
    let below = s.walk([-1.0, 10.0], [1.0, 10.0], 0.0, F, &[]);
    assert!((below[0] - 1.0).abs() < 1e-4, "{below:?}");
}

#[test]
fn getting_out_avoids_wall_and_neighbour() {
    let mut s = Solids::default();
    let exit = |s: &Solids, cars: &[Solid]| s.exit([0.0; 2], 0.0, CAR_HALF, 2.5, 0.0, F, cars);
    assert_eq!(exit(&s, &[]), [2.5, 0.0]);
    s.walls
        .add(&[[1.1, -20.0], [9.0, -20.0], [9.0, 20.0], [1.1, 20.0]]);
    assert!((exit(&s, &[])[0] + 2.5).abs() < 1e-4, "other side");
    let q = exit(&s, &[Solid::car([-2.0, 0.0], 0.0)]);
    assert!(q[1].abs() > 2.3 || q[0].abs() > 3.0, "front or back: {q:?}");
    assert!(s.open(
        q,
        0.0,
        F,
        &[Solid::car([-2.0, 0.0], 0.0), Solid::car([0.0; 2], 0.0)]
    ));
}

#[test]
fn a_blocked_start_moves_to_the_next_free_place() {
    let mut s = with(&[post([0.0; 2], 0.4)]);
    assert!(s.free(s.free_spot([0.0; 2], 0.0, F, &[]), 0.0, F, &[]));
    s.walls
        .add(&[[20.0, 0.0], [40.0, 0.0], [40.0, 20.0], [20.0, 20.0]]);
    let q = s.free_spot([30.0, 10.0], 0.0, F, &[]);
    assert!(!s.walls.inside(q) && s.open(q, 0.0, F, &[]), "{q:?}");
    // A yard without a way out is no place either.
    let ring = |a: f32| [a.sin() * 1.5, a.cos() * 1.5 + 60.0];
    let yard = with(
        &(0..24)
            .map(|k| post(ring(k as f32 * 0.2618), 0.3))
            .collect::<Vec<_>>(),
    );
    let q = yard.free_spot([0.0, 60.0], 0.0, F, &[]);
    assert!((q[1] - 60.0).hypot(q[0]) > 1.8, "{q:?}");
}

#[test]
fn a_car_is_pushed_out_of_a_post_and_told_where() {
    let s = with(&[post([0.3, 2.1], 0.15)]);
    let b = s.bump([0.0; 2], 0.0, CAR_HALF, 0.0).unwrap();
    assert!(
        (b.out[1] + 0.1).abs() < 0.02 && b.out[0].abs() < 1e-3,
        "{b:?}"
    );
    assert!(b.n[1] < -0.99 && (b.at[0] - 0.3).abs() < 1e-3, "{b:?}");
    assert!(s.bump(b.out, 0.0, CAR_HALF, 0.0).is_none());
    assert!(
        s.bump([-1.5, 0.0], 0.0, CAR_HALF, 0.0).is_none(),
        "passes beside it"
    );
}

#[test]
fn a_long_wall_turns_the_car_at_the_corner_that_touches() {
    let mut s = Solids::default();
    s.add_line(&[[1.0, 0.0, -50.0], [1.0, 0.0, 50.0]], 0.1, 1.0);
    let b = s.bump([0.0; 2], 0.1, CAR_HALF, 0.0).unwrap();
    assert!(b.n[0] < -0.99 && b.at[1].abs() < 2.2, "{b:?}");
}
