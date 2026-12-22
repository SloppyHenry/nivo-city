//! Jobs from the street: helping, the lost dog, driving people.

use super::super::crowd_testcity::{city, tick_lights};
use super::super::street_events::{self, begin};
use super::*;

const ME: &str = "ich";

/// A quarter that has run for a minute with player [`ME`] at `at` in `mode`.
fn town(hours: f32, at: [f32; 2], mode: u8) -> Crowd {
    let mut c = city(110, hours, 3);
    run(&mut c, 60.0, |_| None);
    c.regards.players = vec![(at, Default::default())];
    c.wishes.set_players(vec![(ME.into(), at, mode)], 0.1);
    c
}

/// Runs `s` seconds; `me` moves the player.
fn run(c: &mut Crowd, s: f32, me: impl Fn(&Crowd) -> Option<([f32; 2], u8)>) {
    for _ in 0..(s * 10.0) as usize {
        tick_lights(c, 0.1);
        if let Some((at, mode)) = me(c) {
            c.wishes.set_players(vec![(ME.into(), at, mode)], 0.1);
        }
        c.step(0.1, &[]);
    }
}

/// Starts `kind` somewhere in the quarter and returns its main person.
fn start(c: &mut Crowd, kind: Kind) -> usize {
    let mut p = std::mem::take(&mut c.events);
    let spots = [
        [96.0f32, 96.0],
        [64.0, 64.0],
        [128.0, 128.0],
        [64.0, 128.0],
        [30.0, 96.0],
    ];
    let ok = (0..40).any(|k| begin(c, &mut p, kind, spots[k % 5], |_, _| true));
    c.events = p;
    assert!(ok, "{kind:?} did not start");
    c.events.list.last().unwrap().cast[0]
}

fn outcomes(c: &Crowd, state: State) -> usize {
    c.wishes.out.iter().filter(|o| o.state == state).count()
}

#[test]
fn listening_to_the_busker_pays_once() {
    let mut c = town(15.0, [0.0, 0.0], ON_FOOT);
    let i = start(&mut c, Kind::Busker);
    let text = ask(&mut c, ME, i).expect("the busker asks for something");
    assert!(!text.is_empty());
    ask(&mut c, ME, i);
    assert_eq!(outcomes(&c, State::Taken), 1, "one job only");
    let at = c.events.list[0].at;
    run(&mut c, 26.0, |_| Some(([at[0] + 2.0, at[1]], ON_FOOT)));
    let o = c.wishes.out.last().unwrap();
    assert_eq!(o.state, State::Done);
    assert!(o.money > 0 && o.regard > 0);
}

#[test]
fn helping_needs_the_player_at_the_scene() {
    let mut c = town(15.0, [0.0, 0.0], ON_FOOT);
    let i = start(&mut c, Kind::Breakdown);
    let id = c.events.list[0].id;
    let at = c.events.list[0].at;
    street_events::car_found(&mut c, id, Some([at[0] + 4.0, at[1]]));
    ask(&mut c, ME, i);
    run(&mut c, 12.0, |_| Some(([at[0] + 40.0, at[1]], ON_FOOT)));
    assert_eq!(outcomes(&c, State::Done), 0);
    run(&mut c, 12.0, |_| Some((at, ON_FOOT)));
    assert_eq!(outcomes(&c, State::Done), 1);
    assert!(
        c.events.list.iter().all(|e| e.id != id),
        "the car drives on"
    );
}

#[test]
fn a_dog_follows_the_player_back_to_its_owner() {
    let mut c = town(15.0, [0.0, 0.0], ON_FOOT);
    let i = start(&mut c, Kind::LostDog);
    let owner = c.events.list[0].at;
    run(&mut c, 25.0, |_| None);
    let dog = c.events.list[0].dog.as_ref().unwrap().pos;
    assert!(dist(dog, owner) > 15.0, "it ran away: {}", dist(dog, owner));
    run(&mut c, 2.0, |_| Some((dog, ON_FOOT)));
    assert!(c.events.list[0].dog.as_ref().unwrap().with.is_some());
    // Walk back at 4 m/s with the dog at heel.
    let way = dist(dog, owner);
    for k in 0..(way / 0.4) as usize + 30 {
        let t = (k as f32 * 0.4 / way).min(1.0);
        let at = [
            dog[0] + (owner[0] - dog[0]) * t,
            dog[1] + (owner[1] - dog[1]) * t,
        ];
        run(&mut c, 0.1, |_| Some((at, ON_FOOT)));
    }
    assert_eq!(outcomes(&c, State::Done), 1);
    let d = c.walkers[i].dog.as_ref().unwrap();
    assert_ne!(d.act, super::super::crowd_dogs::Act::Loose);
}

#[test]
fn a_ride_goes_where_the_person_wanted_and_pays() {
    let mut c = town(15.0, [0.0, 0.0], DRIVING);
    let i = start(&mut c, Kind::Passenger);
    let e = c.events.list[0].clone();
    let to = c.places.list[e.goal.unwrap()].spot;
    run(&mut c, 20.0, |c| Some((c.walkers[i].pos, DRIVING)));
    assert!(c.walkers[i].mood.rides(), "got in");
    assert_eq!(outcomes(&c, State::Taken), 1);
    // The car is somewhere else: the passenger is still in it.
    run(&mut c, 2.0, |_| Some(([300.0, 300.0], DRIVING)));
    assert_eq!(c.walkers[i].pos, [300.0, 300.0]);
    run(&mut c, 2.0, |_| Some(([to[0] + 6.0, to[1]], DRIVING)));
    let o = c.wishes.out.last().unwrap();
    assert_eq!(o.state, State::Done);
    assert!(o.money >= 10, "pays {}", o.money);
    assert!(c.walkers[i].mood.free() && dist(c.walkers[i].pos, to) < 12.0);
}

#[test]
fn leaving_the_car_ends_the_ride_unpaid() {
    let mut c = town(15.0, [0.0, 0.0], DRIVING);
    let i = start(&mut c, Kind::Passenger);
    run(&mut c, 20.0, |c| Some((c.walkers[i].pos, DRIVING)));
    let at = c.walkers[i].pos;
    run(&mut c, PATIENCE + 1.0, |_| Some((at, ON_FOOT)));
    assert_eq!(outcomes(&c, State::Failed), 1);
    assert_eq!(c.wishes.out.last().unwrap().money, 0);
    assert!(c.walkers[i].mood.free());
}
