//! Passing between the cars, seats, windows and screens.

use super::aboard::Pose;
use super::board::board;
use super::cabin::{Cabins, Car, SASHES, SEATS, Thing};
use super::doc::Doc;
use super::gangway::{COUPLING, cross};
use super::route::Route;
use super::tests_map::line_doc;
use super::timetable::Timetable;

fn times(doc: &Doc) -> Timetable {
    let s = &doc.services[0];
    Timetable::new(Route::new(doc, s).ok().unwrap(), s)
}

#[test]
fn one_walks_through_the_whole_running_train() {
    let doc = line_doc();
    let t = times(&doc);
    let last = t.cars() - 1;
    assert!(last >= 1);
    let mut worst: f64 = 0.0;
    for start in 0..40 {
        for side in [-0.7, 0.0, 0.7] {
            let mut time = f64::from(start) * t.round / 40.0;
            let (mut n, mut l) = (0, [side, 0.95, 6.0]);
            for _ in 0..4000 {
                let q = t.train(0, time);
                let before = Pose::new(t.car(&q, n)).world(l);
                let (m, at) = cross(&t, &q, n, [l[0], l[1], l[2] - 0.05]);
                let after = Pose::new(t.car(&q, m)).world(at);
                let step = (0..3).map(|k| (after[k] - before[k]).powi(2)).sum::<f64>();
                worst = worst.max(step.sqrt());
                assert!(m == n || m == n + 1, "no car is skipped");
                (n, l) = (m, at);
                time += 1.0 / 60.0;
            }
            assert_eq!(n, last, "from {side} at {start}");
            assert!(l[2] > -COUPLING, "nobody leaves the train");
        }
    }
    assert!(worst < 0.16, "a step of {worst} m");
}

#[test]
fn one_can_walk_back_again() {
    let doc = line_doc();
    let t = times(&doc);
    let q = t.train(0, 90.0);
    let (mut n, mut l) = (t.cars() - 1, [0.2, 0.95, -5.0]);
    for _ in 0..2000 {
        (n, l) = cross(&t, &q, n, [l[0], l[1], l[2] + 0.05]);
    }
    assert_eq!(n, 0);
    assert!(l[2] < 7.0);
}

#[test]
fn seats_and_windows_are_beside_the_middle() {
    for n in 0..3 {
        let car = Car { n, cars: 3 };
        let seats: Vec<_> = (0..2 * SEATS).filter_map(|i| car.seat(i)).collect();
        let windows: Vec<_> = (0..2 * SASHES).filter_map(|i| car.sash(i)).collect();
        assert_eq!(seats.len(), if n == 1 { 20 } else { 18 });
        assert_eq!(windows.len(), if n == 1 { 12 } else { 10 });
        for (k, a) in seats.iter().enumerate() {
            // The cushions begin 0.66 m beside the middle; the heads need 0.42 m up to the wall.
            assert!(a[0].abs() > 0.66 && a[0].abs() < 0.7 && a[1].abs() < 7.2);
            for b in &seats[k + 1..] {
                assert!((a[0] - b[0]).hypot(a[1] - b[1]) > 0.4);
            }
        }
    }
}

#[test]
fn the_key_offers_the_seat_first_and_then_the_window() {
    let car = Car { n: 1, cars: 3 };
    let seat = car.seat(5).unwrap();
    let here = [seat[0] * 0.5, seat[1]];
    assert_eq!(car.usable(here, &[], false), Some(Thing::Seat(5)));
    assert!(matches!(car.usable(seat, &[5], true), Some(Thing::Sash(_))));
    assert_eq!(car.usable([0.0, 0.0], &[], false), None);
}

#[test]
fn a_seat_has_one_owner_and_is_free_after_leaving() {
    let mut all = Cabins::default();
    let car = Car { n: 0, cars: 3 };
    let p = car.seat(2).unwrap();
    let train = (1, 0);
    all.use_it("a", train, car, p, Thing::Seat(2)).unwrap();
    assert!(all.use_it("b", train, car, p, Thing::Seat(2)).is_err());
    assert!(
        all.use_it("b", train, car, [0.0, 7.0], Thing::Seat(3))
            .is_err()
    );
    all.settle("a", Some((train, car, p)));
    assert_eq!(all.people(train), vec![(0, 2, "a")]);
    all.take_changed();
    all.settle("a", Some(((1, 1), car, p)));
    assert!(all.people(train).is_empty());
    assert_eq!(all.take_changed(), vec![train]);
    all.use_it("b", train, car, p, Thing::Seat(2)).unwrap();
}

#[test]
fn a_window_tilts_and_closes_for_all() {
    let mut all = Cabins::default();
    let car = Car { n: 1, cars: 3 };
    let p = car.sash(8).unwrap();
    all.use_it("a", (1, 0), car, p, Thing::Sash(8)).unwrap();
    assert_eq!(all.windows((1, 0)), vec![(1, 1 << 8)]);
    assert_eq!(all.known(), vec![(1, 0)]);
    all.use_it("b", (1, 0), car, p, Thing::Sash(8)).unwrap();
    assert!(all.windows((1, 0)).is_empty());
    let end = Car { n: 0, cars: 3 };
    assert!(all.use_it("a", (1, 0), end, p, Thing::Sash(5)).is_err());
}

#[test]
fn the_screens_follow_the_train() {
    let doc = line_doc();
    let (t, s) = (times(&doc), &doc.services[0]);
    let mut seen = Vec::new();
    for second in 0..t.round as usize {
        let time = second as f64 + 0.5;
        let (b, q) = (board(&t, s, 0, time), t.train(0, time));
        assert_eq!(b.stops[b.at], s.stops[q.next]);
        assert_eq!(b.standing, q.stop.is_some());
        if q.stop.is_some() {
            // At the last stop the screens already show the way back.
            assert!(b.at + 1 < b.stops.len());
            let right = t.platform(&q) * if q.forward { 1.0 } else { -1.0 };
            assert_eq!(b.exit, right);
        }
        if seen.last() != Some(&b.stops[b.at]) {
            seen.push(b.stops[b.at]);
        }
    }
    let mut round = s.stops.clone();
    round.extend(s.stops.iter().rev().skip(1));
    assert_eq!(seen, round);
}
