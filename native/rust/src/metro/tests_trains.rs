//! Trains: smooth, on time, never too close.

use super::route::{LANE, Route};
use super::tests_map::line_doc;
use super::timetable::{CAR, Timetable};

fn times(headway: f64) -> Timetable {
    let doc = line_doc();
    let mut line = doc.services[0].clone();
    line.headway = headway;
    Timetable::new(Route::new(&doc, &line).expect("route"), &line)
}

#[test]
fn trains_run_without_jumps_or_jerks() {
    let t = times(120.0);
    let dt = 0.05;
    let mut old = t.train(0, 0.0);
    let mut cars = t.car(&old, 3);
    for i in 1..=(t.round / dt) as usize + 40 {
        let now = t.train(0, f64::from(i as u32) * dt);
        assert!((now.v - old.v).abs() <= 1.01 * dt, "speed jumps at {i}");
        assert!((now.s - old.s).abs() <= 14.01 * dt, "train jumps at {i}");
        let next = t.car(&now, 3);
        for (a, b) in cars.iter().zip(&next) {
            assert!((a.x - b.x).hypot(a.z - b.z) < 14.5 * dt, "car jumps at {i}");
            assert!((a.y - b.y).abs() < 0.045 * 14.5 * dt);
        }
        // Within a car the bogies stay their distance apart.
        let [a, b] = next;
        assert!(((a.x - b.x).hypot(a.z - b.z) - 10.0).abs() < 0.03);
        // So do the cars, on the inner side of a curve as well.
        let front = t.car(&now, 2)[1];
        assert!(((a.x - front.x).hypot(a.z - front.z) - 5.0).abs() < 0.03);
        assert!(now.v == 0.0 || now.door == 0.0, "doors open while running");
        (old, cars) = (now, next);
    }
}

#[test]
fn trains_stop_at_every_platform_in_both_directions() {
    let t = times(120.0);
    let mut seen = Vec::new();
    for second in 0..t.round as usize {
        let q = t.train(0, second as f64 + 0.5);
        if let Some(stop) = q.stop.filter(|_| q.door == 1.0) {
            assert_eq!(q.s, t.route.stops[stop]);
            assert_eq!(t.route.lane(q.s, q.forward).abs(), LANE);
            if seen.last() != Some(&(stop, q.forward)) {
                seen.push((stop, q.forward));
            }
        }
    }
    assert_eq!(seen, [(0, true), (1, true), (2, false), (1, false)]);
}

#[test]
fn the_same_second_gives_the_same_trains_after_every_headway() {
    let t = times(90.0);
    assert!(t.trains >= 2);
    for second in [0.0, 17.3, 1.7e9] {
        let (a, b) = (t.train(1, second), t.train(0, second + 90.0));
        assert!((a.s - b.s).abs() < 1e-4 && a.forward == b.forward);
    }
}

#[test]
fn trains_keep_their_distance_until_the_headway_is_too_short() {
    let free: Vec<u32> = (3..=40)
        .map(|h| h * 10)
        .filter(|h| times(f64::from(*h)).conflict().is_none())
        .collect();
    println!("headways without conflict: {free:?}");
    assert!((120..=400).step_by(10).all(|h| free.contains(&h)));
    assert!(!free.contains(&30));
}

#[test]
fn the_train_fits_the_platform_and_the_lane_change_lies_outside() {
    let t = times(120.0);
    let half = 0.5 * CAR * f64::from(t.cars());
    for (i, s) in t.route.stops.iter().enumerate() {
        for forward in [true, false] {
            let lane = t.route.lane(*s, forward);
            for d in [-half, half] {
                if (i > 0 || d > 0.0) && (i < 2 || d < 0.0) {
                    assert!((t.route.lane(s + d, forward) - lane).abs() < 1e-9);
                }
            }
        }
    }
    assert!(t.route.length() > t.route.stops[2]);
}

#[test]
fn a_board_counts_down_to_the_next_train() {
    let t = times(120.0);
    let last = t.route.stops.len() - 1;
    for at in 0..=last {
        for forward in [true, false] {
            // Nothing leaves beyond the end of the line.
            if at == if forward { last } else { 0 } {
                continue;
            }
            let wait = t.wait(at, forward, 0.0);
            assert!(wait.is_finite() && wait <= 120.0 + 1.0, "stop {at}: {wait}");
            if wait > 2.0 {
                assert!((t.wait(at, forward, 1.0) - (wait - 1.0)).abs() < 1e-6);
            }
        }
    }
}
