//! Scenes in the test quarter: residents have a card, meet players by their relationship
//! and blame the nearest player for an accident.

use super::super::crowd_testcity::city;
use super::super::stimulus::Cause;
use super::*;

fn resident(c: &Crowd) -> usize {
    (0..c.walkers.len())
        .find(|&i| c.walkers[i].resident.is_some() && !c.walkers[i].parked)
        .expect("the quarter has residents")
}

#[test]
fn card_names_the_resident_and_their_plan() {
    let c = city(120, 8.0, 3);
    let i = resident(&c);
    let card = card(&c, i);
    assert_eq!(card["schluessel"], key(c.walkers[i].id));
    assert!(!card["name"].as_str().unwrap().is_empty());
    assert!(!card["tut"].as_str().unwrap().is_empty());
    assert_eq!(id_of(&key(42)), Some(42));
    assert_eq!(id_of("npc:x"), None);
    assert_eq!(name(42), name(42), "same name every time");
}

#[test]
fn friends_greet_enemies_flee() {
    let mut c = city(120, 8.0, 3);
    let i = resident(&c);
    let id = c.walkers[i].id;
    let p = c.walkers[i].pos;
    let near = [p[0] + 1.5, p[1]];
    c.regards.players = vec![(near, HashMap::from([(id, 80)]))];
    meet(&mut c);
    assert!(c.walkers[i].soc.greet_left > 0.0, "friend does not greet");
    let mut c = city(120, 8.0, 3);
    c.regards.players = vec![(near, HashMap::from([(id, -90)]))];
    meet(&mut c);
    assert_eq!(c.walkers[i].react.act, Act::Flee);
}

#[test]
fn accidents_are_blamed_on_the_nearest_player() {
    let mut c = city(120, 8.0, 3);
    let i = resident(&c);
    let (id, p) = (c.walkers[i].id, c.walkers[i].pos);
    let far = [p[0] + 500.0, p[1]];
    c.regards.players = vec![(far, HashMap::new()), ([p[0] + 3.0, p[1]], HashMap::new())];
    c.senses.log.push((Cause::KnockOut, p, id));
    judge(&mut c);
    assert_eq!(c.regards.changes.get(&(1, id)), Some(&-30));
    assert!(c.regards.changes.keys().all(|(k, _)| *k == 1));
}

#[test]
fn index_of_finds_residents_and_passers_by() {
    let mut c = city(60, 8.0, 3);
    let passer = (0..c.walkers.len())
        .find(|&i| c.walkers[i].resident.is_none() && !c.walkers[i].parked)
        .expect("quarter has passers-by");
    let res = resident(&c);
    assert_eq!(index_of(&c, &key(c.walkers[passer].id)), Some(passer));
    assert_eq!(index_of(&c, &key(c.walkers[res].id)), Some(res));
    assert_eq!(index_of(&c, "bew:999999"), None);
    c.walkers[passer].parked = true;
    assert_eq!(index_of(&c, &key(c.walkers[passer].id)), None);
}
