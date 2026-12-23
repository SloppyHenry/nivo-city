//! Groups in front of the pub, unsteady walkers at night.

use super::super::crowd_testcity::{city, tick_lights};
use super::super::crowd_venue::LINE_MAX;
use super::super::crowd_visits::Stage;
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
    let doors: Vec<usize> = c.places.near(at, SAME_VENUE).collect();
    let fullest = (doors.into_iter())
        .filter(|&k| c.places.list[k].kind == Kind::PubDoor)
        .map(|k| c.places.list[k].users)
        .max();
    assert_eq!(fullest, Some(GROUP), "a full group at a door");
}

/// At night a club has a queue, and those in front are let in one after the other.
#[test]
fn clubs_have_a_queue_that_moves() {
    let mut c = city(140, 23.5, 4);
    let club = (c.places.list.iter())
        .position(|p| p.kind == Kind::Club)
        .unwrap();
    let node = c.places.list[club].node;
    for i in 0..60 {
        if c.walkers[i].follow.is_none() && c.walkers[i].resident.is_none() {
            c.bring(i, node);
        }
    }
    let (mut longest, mut inside, mut smoking) = (0, 0, 0);
    for _ in 0..3000 {
        tick_lights(&mut c, 0.1);
        c.step(0.1, &[]);
        let line = c.places.list[club].line.clone();
        longest = longest.max(line.len());
        let v = |i: usize| c.walkers[i].visit.as_ref();
        let within = |i: usize| {
            v(i).is_some_and(|v| {
                v.place == club && v.phase == Phase::Stay && v.stage == Stage::Plain
            })
        };
        inside = inside.max((0..c.walkers.len()).filter(|&i| within(i)).count());
        smoking = smoking.max((0..c.walkers.len()).filter(|&i| smokes(&c, i)).count());
    }
    assert!((2..=LINE_MAX).contains(&longest), "queue of {longest}");
    assert!(inside >= 3, "only {inside} got in");
    assert!(smoking >= 1, "nobody smokes outside");
}

/// Guests of a pub go in and out a few times before they walk home.
#[test]
fn an_evening_has_rounds() {
    let mut c = city(20, 23.0, 4);
    let bar = (c.places.list.iter())
        .position(|p| p.kind == Kind::Bar)
        .unwrap();
    let after = rounds(&mut c, bar);
    assert!(!after.is_empty());
    assert_eq!(c.places.list[after[0]].kind, Kind::PubDoor);
}
