use super::*;

const DT: f32 = 1.0 / 30.0;
const NORTH: [f32; 2] = [0.0, 1.0];

fn dist(a: [f32; 2], b: [f32; 2]) -> f32 {
    let d = sub(a, b);
    dot(d, d).sqrt()
}

/// Walks the owner north at `speed` for `secs`; returns the owner's end and the largest gap.
fn walk(p: &mut PetWalk, speed: f32, secs: f32) -> ([f32; 2], f32) {
    let mut owner = [0.0, 0.0];
    let mut widest = 0.0f32;
    for _ in 0..(secs / DT) as usize {
        owner[1] += speed * DT;
        p.step(owner, NORTH, speed, DT);
        widest = widest.max(dist(p.pos, owner));
    }
    (owner, widest)
}

#[test]
fn a_dog_stays_within_the_leash() {
    let mut p = PetWalk::new(Quirk::Sniffs, 1.4, 0.9, true, 7);
    let (owner, widest) = walk(&mut p, 1.4, 60.0);
    assert!(widest <= LEASH + 1e-3, "{widest}");
    assert!(dist(p.pos, owner) <= LEASH + 1e-3);
}

#[test]
fn the_pet_sits_down_when_the_owner_waits() {
    let mut p = PetWalk::new(Quirk::Sniffs, 1.4, 0.9, true, 3);
    walk(&mut p, 1.4, 2.0);
    let owner = [0.0, 2.8];
    for _ in 0..30 {
        p.step(owner, NORTH, 0.0, DT);
    }
    assert_eq!(p.act, Act::Stand);
    for _ in 0..150 {
        p.step(owner, NORTH, 0.0, DT);
    }
    assert_eq!(p.act, Act::Sit);
    p.step(owner, NORTH, 1.4, DT);
    assert_eq!(p.act, Act::Walk);
}

#[test]
fn the_donkey_balks_and_then_gives_in() {
    let mut p = PetWalk::new(Quirk::Balks, 1.1, 1.6, true, 11);
    let mut owner = [0.0f32, 0.0];
    let (mut balked, mut widest) = (false, 0.0f32);
    for _ in 0..(300.0 / DT) as usize {
        owner[1] += 1.2 * DT;
        p.step(owner, NORTH, 1.2, DT);
        balked |= p.act == Act::Balk;
        widest = widest.max(dist(p.pos, owner));
    }
    assert!(balked, "in five minutes a donkey balks at least once");
    assert!(widest <= p.reach() * BALK_STRETCH + 1e-3);
}

#[test]
fn the_cat_dawdles_sometimes() {
    let mut p = PetWalk::new(Quirk::Dawdles, 1.2, 0.8, true, 5);
    let mut owner = [0.0f32, 0.0];
    let mut stood = 0;
    for _ in 0..(120.0 / DT) as usize {
        owner[1] += 1.0 * DT;
        p.step(owner, NORTH, 1.0, DT);
        stood += usize::from(p.act == Act::Stand);
    }
    assert!(stood > 0);
}

#[test]
fn the_hedgehog_is_slow_but_catches_up() {
    let mut p = PetWalk::new(Quirk::Slow, 0.55, 0.45, false, 2);
    let (_, widest) = walk(&mut p, 1.4, 30.0);
    assert!(widest <= FREE_FAR + 1e-3, "{widest}");
    assert!(widest > FREE_NEAR, "a slow pet falls behind first");
}

#[test]
fn the_mouse_rides_on_the_shoulder_and_far_jumps_are_followed() {
    let mut m = PetWalk::new(Quirk::Shoulder, 1.0, 0.35, false, 1);
    m.step([5.0, 5.0], NORTH, 1.0, DT);
    assert_eq!((m.pos, m.act), ([5.0, 5.0], Act::Shoulder));
    let mut d = PetWalk::new(Quirk::Sniffs, 1.4, 0.9, true, 1);
    d.step([0.0, 0.0], NORTH, 0.0, DT);
    d.step([500.0, 0.0], NORTH, 0.0, DT);
    assert!(
        dist(d.pos, [500.0, 0.0]) < 2.0,
        "after a ride the pet is beside its owner"
    );
}

#[test]
fn sounds_come_now_and_then() {
    let mut p = PetWalk::new(Quirk::Sniffs, 1.4, 0.9, true, 9);
    let sounds = (0..(120.0 / DT) as usize)
        .filter(|_| p.step([0.0, 0.0], NORTH, 0.0, DT))
        .count();
    assert!((2..=7).contains(&sounds), "{sounds}");
}
