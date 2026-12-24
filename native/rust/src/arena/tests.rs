use super::audience::{Audience, LOOKS, NEAR_M, PER_FAR, on_floor};
use super::programme::{BANDS, Phase, moment};
use crate::sim::nightlife;

fn hall() -> Audience {
    let seats: Vec<[f32; 4]> = (0..3000)
        .map(|i| {
            [
                18.5 + (i / 60) as f32 * 0.8,
                1.2,
                (i % 60) as f32 * 0.56 - 16.0,
                90.0,
            ]
        })
        .collect();
    Audience::new(7, &seats)
}

#[test]
fn every_band_plays_and_never_twice_in_a_row() {
    for seed in 0..20 {
        let list: Vec<usize> = (0..400)
            .map(|d| moment(seed, f64::from(d) * 24.0 + 22.0).main)
            .collect();
        assert!(list.windows(2).all(|w| w[0] != w[1]), "seed {seed}");
        for round in list.chunks(BANDS.len()) {
            let mut r = round.to_vec();
            r.sort_unstable();
            r.dedup();
            assert_eq!(r.len(), BANDS.len(), "seed {seed}");
        }
    }
}

#[test]
fn an_evening_goes_from_the_doors_to_an_empty_hall() {
    let at = |h: f64| moment(3, 48.0 + h);
    assert_eq!(at(12.0).phase, Phase::Closed);
    assert_eq!(at(19.5).phase, Phase::Doors);
    assert_eq!(at(20.5).phase, Phase::Support);
    assert_eq!(at(22.0).phase, Phase::Main);
    assert_eq!(at(24.3).phase, Phase::Leaving);
    assert_eq!(at(25.0).phase, Phase::Closed);
    assert_ne!(at(20.5).stage, at(20.5).main);
    assert_eq!(
        at(24.3).main,
        at(22.0).main,
        "past midnight it is still that evening"
    );
    assert_eq!(at(20.5).outside, at(22.0).main, "outside the main band");
    let mut last = at(18.9).fill;
    for k in 0..700 {
        let fill = at(18.9 + f64::from(k) * 0.01).fill;
        assert!((0.0..=1.0).contains(&fill) && (fill - last).abs() < 0.03);
        last = fill;
    }
}

#[test]
fn by_day_the_walls_outside_go_through_all_bands() {
    let mut seen = [false; BANDS.len()];
    for k in 0..100 {
        seen[moment(5, 6.0 + f64::from(k) * 0.1).outside] = true;
    }
    assert!(seen.iter().all(|s| *s));
}

#[test]
fn nobody_stands_on_the_catwalk_or_at_the_desks() {
    let a = hall();
    let stand: Vec<_> = a.places.iter().filter(|p| !p.sits).collect();
    assert!((900..2000).contains(&stand.len()), "{}", stand.len());
    for p in stand {
        assert!(on_floor(p.pos[0], p.pos[2]));
        // Looks towards the stage at +z.
        assert!(-libm::cosf(p.yaw) > 0.0, "{p:?}");
    }
    assert!(!on_floor(0.0, 15.0) && !on_floor(3.0, 7.0) && !on_floor(-4.0, -8.0));
    assert!(on_floor(8.0, 15.0) && on_floor(-10.0, 0.0));
}

#[test]
fn the_number_of_people_stays_below_the_limit() {
    let a = hall();
    let count = a.count(1.0, 1500);
    assert_eq!(count, 1500);
    assert_eq!(a.count(0.0, 1500), 0);
    let eye = [6.0, 1.7, 14.0];
    let near = a.near(count, eye, 20, &[]);
    assert_eq!(near.len(), 20);
    let far = a.far(count, &near, &[[0.1, 0.2, 0.3, 1.0]; LOOKS as usize]);
    assert_eq!(far.len(), (count - near.len()) * PER_FAR);
    assert!(a.near(count, [0.0, 1.7, -80.0], 20, &[]).is_empty());
    assert!(near.iter().all(|&i| {
        let p = a.places[i].pos;
        (p[0] - eye[0]).hypot(p[2] - eye[2]) <= NEAR_M
    }));
}

/// A small step of the camera swaps few figures: building one takes time.
#[test]
fn figures_do_not_flicker_while_the_camera_moves() {
    let a = hall();
    let first = a.near(1500, [9.0, 1.7, 10.0], 20, &[]);
    let next = a.near(1500, [9.3, 1.7, 10.0], 20, &first);
    assert!(next.iter().filter(|i| !first.contains(i)).count() <= 2);
}

#[test]
fn every_clip_exists_and_seated_people_sit() {
    let a = hall();
    for i in 0..a.places.len() {
        for (energy, cheer) in [(0.1, false), (1.0, false), (1.0, true)] {
            let (name, _) = a.clip(i, energy, cheer);
            let clip = nightlife::clip(name).unwrap_or_else(|| panic!("{name}"));
            assert_eq!(clip.sitzt, a.places[i].sits, "{name}");
        }
    }
}

#[test]
fn the_audience_makes_room_for_players() {
    let mut a = hall();
    let all = a.places.len();
    let i = a.places.iter().position(|p| p.sits).unwrap();
    let p = a.places[i].pos;
    assert!(a.keep_free(&[[p[0], p[1] + 0.45, p[2]]]));
    assert!(!a.keep_free(&[[p[0], p[1] + 0.45, p[2]]]), "no change");
    assert_eq!(a.far(all, &[], &[]).len(), (all - 1) * PER_FAR);
    assert!(!a.near(all, p, all, &[]).contains(&i));
    assert!(a.keep_free(&[]));
    assert_eq!(a.far(all, &[], &[]).len(), all * PER_FAR);
}
