//! Umbrellas, hurry, shelter and empty benches in the rain.

use super::super::crowd_testcity::{city, tick_lights};
use super::*;

fn town(rain: f32) -> Crowd {
    let mut c = city(110, 14.0, 2);
    // Walls: one house front behind every sidewalk along x.
    for gz in 0..4 {
        let z = gz as f32 * 64.0 + 6.0 + 2.6;
        c.walls
            .add(&[[10.0, z], [180.0, z], [180.0, z + 6.0], [10.0, z + 6.0]]);
    }
    for i in 0..c.walkers.len() {
        c.walkers[i].mood.opens_at = if i % 2 == 0 { 0.2 } else { 2.0 };
    }
    c.places.rain = rain;
    c
}

fn run(c: &mut Crowd, s: f32, mut each: impl FnMut(&Crowd)) {
    for _ in 0..(s * 10.0) as usize {
        tick_lights(c, 0.1);
        c.step(0.1, &[]);
        each(c);
    }
}

fn sheltering(c: &Crowd) -> usize {
    let s = c.walkers.iter().filter_map(|w| w.stop.as_ref());
    s.filter(|s| s.kind == Aside::Shelter).count()
}

fn outside(c: &Crowd) -> usize {
    let v = c.walkers.iter().filter(|w| w.resident.is_none());
    v.filter_map(|w| w.visit.as_ref())
        .filter(|v| outdoors(c.places.list[v.place].kind))
        .count()
}

#[test]
fn rain_makes_people_hurry_and_shelter_until_it_stops() {
    let mut c = town(0.9);
    let mut most = 0;
    run(&mut c, 120.0, |c| most = most.max(sheltering(c)));
    assert!(most >= 1, "nobody took shelter");
    let rush = |k: usize| {
        let w = c.walkers.iter().enumerate();
        w.filter(|(i, w)| i % 2 == k && w.follow.is_none())
            .all(|(_, w)| {
                if k == 0 {
                    w.mood.rush <= 1.0
                } else {
                    w.mood.rush > 1.2
                }
            })
    };
    assert!(rush(0), "under an umbrella nobody hurries");
    assert!(rush(1), "without one everybody does");
    c.places.rain = 0.0;
    run(&mut c, 20.0, |_| {});
    assert_eq!(sheltering(&c), 0);
}

#[test]
fn benches_empty_in_the_rain() {
    let count = |rain: f32| {
        let mut c = town(rain);
        let mut sum = 0;
        run(&mut c, 240.0, |c| sum += outside(c));
        sum
    };
    let (dry, wet) = (count(0.0), count(0.9));
    assert!(wet * 3 < dry, "dry {dry}, wet {wet}");
}
