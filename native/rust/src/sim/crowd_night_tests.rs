//! Groups in front of the pub, unsteady walkers at night.

use super::super::crowd_testcity::{city, tick_lights};
use super::*;

/// Runs a quarter for `s` seconds: most people at once at pub doors, whether anybody drank.
fn evening(hours: f32, s: f32) -> (usize, usize) {
    let mut c = city(110, hours, 4);
    let (mut most, mut drunk) = (0, 0);
    for _ in 0..(s * 10.0) as usize {
        tick_lights(&mut c, 0.1);
        c.step(0.1, &[]);
        let at = |w: &super::super::crowd_person::Walker| {
            let v = w.visit.as_ref().filter(|v| v.phase == Phase::Stay);
            v.is_some_and(|v| c.places.list[v.place].kind == Kind::PubDoor)
        };
        most = most.max(c.walkers.iter().filter(|w| at(w)).count());
        drunk = drunk.max((0..c.walkers.len()).filter(|&i| shows(&c, i)).count());
    }
    (most, drunk)
}

#[test]
fn pubs_draw_groups_at_night_and_send_some_home_unsteady() {
    let (group, drunk) = evening(23.0, 400.0);
    assert!(group >= 2, "at the door: {group}");
    assert!(drunk >= 1, "nobody walks unsteadily");
}

#[test]
fn mornings_are_sober() {
    assert_eq!(evening(9.0, 120.0), (0, 0));
}

#[test]
fn night_spans_midnight() {
    assert!(is_night(23.0) && is_night(3.0) && !is_night(12.0) && !is_night(21.0));
}

#[test]
fn people_appear_as_guests_of_a_pub_close_by() {
    let mut c = city(60, 23.5, 4);
    let door = (c.places.list.iter())
        .position(|p| p.kind == Kind::PubDoor)
        .unwrap();
    let at = c.places.list[door].spot;
    let alone: Vec<usize> = (0..60)
        .filter(|&i| c.walkers[i].follow.is_none() && c.walkers[i].party == 1)
        .collect();
    let guests = alone.iter().filter(|&&i| appear(&mut c, i, at)).count();
    assert!(guests > 3, "only {guests}");
    let there: usize = (c.walkers.iter())
        .filter(|w| w.visit.as_ref().is_some_and(|v| v.place == door))
        .count();
    assert_eq!(there, GROUP as usize, "a full group at the door");
}
