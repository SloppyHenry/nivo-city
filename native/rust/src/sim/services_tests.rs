//! Ambulance and police calls.

use super::super::crowd_testcity::{city, tick_lights};
use super::super::wishes::DRIVING;
use super::*;

const ME: &str = "ich";

fn town() -> Crowd {
    let mut c = city(80, 12.0, 5);
    c.wishes.set_players(vec![(ME.into(), [0.0, 0.0], 1)], 0.1);
    for _ in 0..300 {
        tick_lights(&mut c, 0.1);
        c.step(0.1, &[]);
    }
    c
}

fn knock_out(c: &mut Crowd) -> usize {
    let i = (0..c.walkers.len())
        .find(|&i| c.walkers[i].visit.is_none() && c.walkers[i].follow.is_none())
        .unwrap();
    c.walkers[i].hit.phase = Phase::Out(0.1);
    down(c, i);
    i
}

#[test]
fn the_victim_waits_for_the_ambulance() {
    let mut c = town();
    let i = knock_out(&mut c);
    let at = c.walkers[i].pos;
    for k in 0..400 {
        c.services.set_units(vec![(AMBULANCE, at, k > 300)]);
        step(&mut c, 0.1);
        if k == 299 {
            assert_eq!(c.services.calls.len(), 1, "still waiting");
        }
    }
    assert!(c.services.calls.is_empty(), "treated");
}

#[test]
fn without_a_car_nobody_waits_long() {
    let mut c = town();
    knock_out(&mut c);
    (0..60).for_each(|_| step(&mut c, 0.1));
    assert!(c.services.calls.is_empty());
}

/// Drives at `v` m/s for `s` seconds with the police `behind` m behind.
fn drive(c: &mut Crowd, x: &mut f32, v: f32, s: f32, behind: f32) {
    for _ in 0..(s * 10.0) as usize {
        *x += v * 0.1;
        c.wishes
            .set_players(vec![(ME.into(), [*x, 0.0], DRIVING)], 0.1);
        c.services
            .set_units(vec![(POLICE, [*x - behind, 0.0], false)]);
        step(c, 0.1);
    }
}

#[test]
fn racing_again_and_again_brings_the_police_and_a_fine() {
    let mut c = town();
    let mut x = 0.0;
    for _ in 0..3 {
        assert!(c.services.calls.is_empty());
        drive(&mut c, &mut x, 25.0, 3.0, 100.0);
        drive(&mut c, &mut x, 8.0, 13.0, 100.0);
    }
    assert_eq!(c.services.calls.len(), 1);
    drive(&mut c, &mut x, 0.0, 4.0, 10.0);
    let o = c.wishes.out.last().unwrap();
    assert!(o.money < 0 && o.standing < 0 && o.cred > 0);
    assert!(c.services.calls.is_empty());
}

#[test]
fn getting_away_costs_nothing() {
    let mut c = town();
    let mut x = 0.0;
    for _ in 0..3 {
        drive(&mut c, &mut x, 25.0, 3.0, 100.0);
        drive(&mut c, &mut x, 8.0, 13.0, 100.0);
    }
    drive(&mut c, &mut x, 15.0, CHASE, 100.0);
    let o = c.wishes.out.last().unwrap();
    assert_eq!((o.state, o.money), (State::Failed, 0));
    assert!(c.services.calls.is_empty());
}
