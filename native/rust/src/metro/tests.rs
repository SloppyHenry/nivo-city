use super::curve::{Node, join, max_curvature};
use super::edit::{Edit, Street};
use super::hall::Wish;
use super::line::{Line, Obstacle, STEP};
use super::net::{MIN_RADIUS, Net};
use super::profile::MAX_GRADE;
use super::shift::What;
use super::snap::Way;
use crate::alignment::element::{Pose, end};
use crate::alignment::fit::wrap;

pub const R: f64 = 8.0;

pub fn wish(h: f64, link: bool) -> Wish {
    Wish {
        len: 64.0,
        h,
        link,
        free: false,
    }
}

/// Two streets crossing at right angles and a canal beside them.
pub fn town(way: Way) -> Edit {
    let street = |a, b| Street { a, b, half: 8.0 };
    Edit {
        way,
        streets: vec![
            street([-600.0, 0.0], [600.0, 0.0]),
            street([0.0, -600.0], [0.0, 600.0]),
        ],
        obstacles: vec![Obstacle {
            a: [300.0, -600.0],
            b: [300.0, 600.0],
            half: 9.0,
            top: -7.8,
        }],
        ..Edit::default()
    }
}

pub fn hall(e: &mut Edit, p: [f64; 2], h: f64) {
    e.hall_to(p, R, &wish(h, false));
    e.hall_click();
}

/// Draws through `points`; the first starts the track.
pub fn draw(e: &mut Edit, points: &[[f64; 2]]) {
    e.draw_start(points[0], R);
    for p in &points[1..] {
        e.draw_to(*p, R, false, false);
        if e.draw_click() {
            return;
        }
    }
    e.draw_finish();
}

pub fn check_smooth(net: &Net, e: &Edit) {
    for t in &net.tracks {
        let line = Line::new(net, t, &e.obstacles);
        for (i, p) in line.pieces.iter().enumerate() {
            let (a, b) = (line.nodes[i], line.nodes[i + 1]);
            let els = p.as_ref().expect("piece");
            let start = Pose {
                x: a.x,
                z: a.z,
                h: a.h,
            };
            let q = end(start, els);
            assert!((q.x - b.x).hypot(q.z - b.z) < 1e-4, "gap in piece {i}");
            assert!(wrap(q.h - b.h).abs() < 1e-8, "kink in piece {i}");
            assert!((els[0].k0 - a.k).abs() < 1e-9 && (els[2].k1 - b.k).abs() < 1e-9);
        }
        assert!(
            line.radius() >= MIN_RADIUS - 0.01,
            "radius {}",
            line.radius()
        );
        assert!(line.profile.steepest() <= MAX_GRADE + 1e-6);
    }
}

#[test]
fn joins_reach_the_end_and_reproduce_arcs() {
    let (mut fails, mut fine) = (0, 0);
    for i in 0..4000 {
        let f = |n: i32| f64::from((i * n) % 997) / 997.0 * 2.0 - 1.0;
        let a = Node {
            x: 0.0,
            z: 0.0,
            h: f(31) * 1.4,
            k: f(57) * 0.01,
        };
        let b = Node {
            x: 100.0,
            z: 0.0,
            h: f(83) * 1.4,
            k: f(119) * 0.01,
        };
        let Some(els) = join(&a, &b) else {
            fails += 1;
            continue;
        };
        let start = Pose {
            x: 0.0,
            z: 0.0,
            h: a.h,
        };
        let q = end(start, &els);
        // Only curves that may be built have to be exact.
        if max_curvature(&els) <= 1.0 / 50.0 {
            assert!((q.x - 100.0).hypot(q.z) < 1e-5, "{i}: {q:?}");
            fine += 1;
        }
    }
    assert!(fails == 0 && fine > 200, "{fails} failed, {fine} buildable");
    let (r, t): (f64, f64) = (90.0, 0.5);
    let node = |a: f64| Node {
        x: r * a.sin(),
        z: r * (1.0 - a.cos()),
        h: a,
        k: 1.0 / r,
    };
    let els = join(&node(0.0), &node(2.0 * t)).expect("arc");
    assert!((max_curvature(&els) - 1.0 / r).abs() < 1e-7);
}

#[test]
fn drawn_track_runs_through_the_points_without_kinks() {
    for way in [Way::Magnet, Way::Click] {
        let mut e = town(way);
        hall(&mut e, [-300.0, 2.0], 0.0);
        draw(
            &mut e,
            &[
                [-268.0, 0.0],
                [-170.0, 20.0],
                [-80.0, 90.0],
                [20.0, 120.0],
                [130.0, 60.0],
            ],
        );
        assert_eq!(e.net.tracks.len(), 1);
        let t = &e.net.tracks[0];
        assert!(t.a.is_some() && t.points.len() == 4);
        assert!(t.points[1].node.dist([-80.0, 90.0]) < 0.01);
        check_smooth(&e.net, &e);
    }
}

#[test]
fn drag_leaves_the_rest_untouched() {
    let mut e = town(Way::Magnet);
    let p: Vec<[f64; 2]> = (0..9)
        .map(|i| {
            [
                -560.0 + 100.0 * f64::from(i),
                60.0 + 25.0 * f64::from(i % 3),
            ]
        })
        .collect();
    draw(&mut e, &p);
    let before = Line::new(&e.net, &e.net.tracks[0], &[]);
    let id = e.net.tracks[0].id;
    let at = p[4];
    e.drag_start(What::Point(id, 4), at);
    for i in 1..=40 {
        e.drag_to([at[0], at[1] + f64::from(i)], R, true);
    }
    e.drag_end();
    let after = Line::new(&e.net, &e.net.tracks[0], &[]);
    for i in 0..before.pieces.len() {
        let same = before.pieces[i] == after.pieces[i];
        assert_eq!(same, i != 3 && i != 4, "piece {i}");
    }
    check_smooth(&e.net, &e);
    assert!(e.step_back(false));
    assert_eq!(
        Line::new(&e.net, &e.net.tracks[0], &[]).pieces,
        before.pieces
    );
    assert!(e.step_back(true));
}

#[test]
fn grabbing_a_track_does_not_move_it() {
    let mut e = town(Way::Magnet);
    draw(
        &mut e,
        &[
            [-500.0, 80.0],
            [-380.0, 140.0],
            [-240.0, 120.0],
            [-120.0, 60.0],
        ],
    );
    let old = Line::new(&e.net, &e.net.tracks[0], &[]);
    let what = e.pick([-300.0, 138.0], 30.0).expect("track");
    assert!(matches!(what, What::Track(..)));
    e.drag_start(what, [-300.0, 138.0]);
    let net = &e.drag.as_ref().expect("drag").net;
    let new = Line::new(net, &net.tracks[0], &[]);
    let mut off: f64 = 0.0;
    for i in 0..new.pieces.len() {
        for s in new.sections(i, STEP) {
            off = off.max(old.nearest([s.x, s.z]).expect("near").2);
        }
    }
    println!("grab moves the track by {off:.4} m");
    assert!(off < 0.05, "{off}");
}

#[test]
fn station_on_a_track_splits_it() {
    let mut e = town(Way::Magnet);
    draw(
        &mut e,
        &[
            [-500.0, 80.0],
            [-380.0, 100.0],
            [-240.0, 120.0],
            [-60.0, 130.0],
        ],
    );
    e.hall_to([-300.0, 116.0], R, &wish(0.0, false));
    e.hall_click();
    assert_eq!((e.net.tracks.len(), e.net.stations.len()), (2, 1));
    assert!(e.net.tracks.iter().all(|t| t.a.is_some() || t.b.is_some()));
    check_smooth(&e.net, &e);
}

#[test]
fn stations_link_and_move_with_their_tracks() {
    let mut e = town(Way::Magnet);
    for p in [[-400.0, 3.0], [-150.0, -4.0], [120.0, 1.0]] {
        e.hall_to(p, R, &wish(0.0, true));
        e.hall_click();
    }
    assert_eq!((e.net.stations.len(), e.net.tracks.len()), (3, 2));
    let id = e.net.stations[1].id;
    e.drag_start(What::Station(id), [-150.0, 0.0]);
    for i in 1..=60 {
        e.drag_to([-150.0, f64::from(i)], R, true);
        check_smooth(&e.shown, &e);
    }
    e.drag_end();
    check_smooth(&e.net, &e);
}

#[test]
fn track_dives_below_water_and_depth_keeps_the_grade() {
    let mut e = town(Way::Magnet);
    hall(&mut e, [120.0, 0.0], 0.0);
    draw(
        &mut e,
        &[
            [152.0, 0.0],
            [230.0, 0.0],
            [300.0, 0.0],
            [400.0, 0.0],
            [480.0, 0.0],
        ],
    );
    let t = &e.net.tracks[0];
    let line = Line::new(&e.net, t, &e.obstacles);
    let (_, s, _) = line.nearest([300.0, 0.0]).expect("near");
    assert!(s.y <= -7.79, "{}", s.y);
    check_smooth(&e.net, &e);
    let what = What::Point(t.id, 0);
    for _ in 0..30 {
        e.sink(what, -1.0);
    }
    assert!(e.guide.led, "the grade must stop the point");
    check_smooth(&e.net, &e);
    let steps = e.undo.len();
    e.sink(what, 1.0);
    assert_eq!(e.undo.len(), steps, "repeated steps count as one");
}
