//! Tests of [`super`] (crowd_trip.rs).

use super::super::crowd_testcity::{city, tick_lights};
use super::*;

/// Passers-by go in at the end of their errand and come out again with a new one;
/// someone brought back near the player steps out of a door.
#[test]
fn errands_end_inside_and_start_again() {
    let mut c = city(60, 12.0, 4);
    let n = c.walkers.len();
    let levels = vec![0u8; n];
    let mut inside = vec![false; n];
    let mut out_again = 0;
    for _ in 0..20 * 900 {
        tick_lights(&mut c, 0.05);
        c.step(0.05, &levels);
        for (i, was) in inside.iter_mut().enumerate() {
            let pose = crowd_visits::pose(&c, i).0;
            let end = c.walkers[i]
                .visit
                .as_ref()
                .is_some_and(|v| is_end(c.places.list[v.place].kind));
            if pose == Pose::Inside && end && c.walkers[i].resident.is_none() {
                *was = true;
            } else if *was && c.walkers[i].visit.is_none() {
                *was = false;
                out_again += 1;
                assert!(heading(&c, i), "came out without a new errand");
            }
        }
    }
    assert!(out_again > 3, "only {out_again} came out again");
    let i = (0..n)
        .find(|&i| c.walkers[i].resident.is_none() && c.walkers[i].follow.is_none())
        .unwrap();
    if c.walkers[i].state != State::Cross {
        assert!(c.park(i));
        let node = c
            .places
            .list
            .iter()
            .find(|p| p.kind == Kind::Home)
            .unwrap()
            .node;
        assert!(c.bring(i, node));
        assert_eq!(
            crowd_visits::pose(&c, i).0,
            Pose::Inside,
            "appears at a door"
        );
    }
}
