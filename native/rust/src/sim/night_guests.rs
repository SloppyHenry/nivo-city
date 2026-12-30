//! Who is in a pub, bar or club right now, and what they do: a pure function of the house,
//! the clock and the weather, so the server and every player see the same people without a
//! word on the wire. Only houses somebody looks at are worked out.

use super::crowd_places::Kind;
use super::crowd_venue::busy;
use super::night_stands::{self, PAIR_CLIPS, Role, Stand, chance, mix};
use super::nightlife;
use crate::show::console::{Reach, reach};

#[derive(Clone, Debug, PartialEq)]
pub struct Guest {
    /// Index of the stand in [`night_stands::of`].
    pub stand: usize,
    /// The person: the same number is the same look.
    pub person: u64,
    pub clip: &'static str,
    /// Seconds the clip has been running.
    pub since: f32,
}

/// The clock and the weather for a house.
#[derive(Clone, Copy, Debug)]
pub struct Now {
    pub seconds: f64,
    /// Hour of the day in the game.
    pub hours: f32,
    /// Rain (0..1): nobody sits outside in it.
    pub rain: f32,
}

/// Somebody stays this long (s): shortest, and how much longer at most.
const STAY: (f64, f64) = (100.0, 160.0);
/// After this time (s) they do something else.
const DOES: f64 = 14.0;
/// A turn at the pool table: one shoots, the other one watches (s).
const TURN: f64 = 9.0;
/// Darts are thrown one after the other, then fetched (s, throws).
const THROW: f64 = 2.0;
const THROWS: f64 = 3.0;
const DART_ROUND: f64 = 13.0;
/// The band plays once the house is this busy.
const BAND_FROM: f32 = 0.5;

/// How much of the busiest hour's crowd each art of stand gets.
fn share(art: &str) -> f32 {
    match art {
        "barhocker" => 0.75,
        "sitz" => 0.55,
        "sofa" => 0.6,
        "steh" => 0.6,
        "tanzflaeche" => 0.8,
        "raucher" => 0.7,
        "billard_stoss" => 0.85,
        "waerme" | "feuer" => 0.4,
        // Nobody sunbathes at night, a few do lie there and look at the stars.
        "liege" => 0.3,
        _ => 0.5,
    }
}

/// How full the house `model` is at `hours` (0 = closed .. 1).
pub fn open(model: &str, hours: f32) -> f32 {
    busy(nightlife::kind(model), hours).unwrap_or(0.0)
}

/// The house at `x, z` as a number: neighbours have different guests.
pub fn house_seed(x: f64, z: f64) -> u64 {
    mix(x.round() as i64 as u64, z.round() as i64 as u64, 11)
}

/// Everybody in house `seed` of `model`; stands in `taken` are used by players.
pub fn guests(model: &str, seed: u64, now: Now, taken: &[usize]) -> Vec<Guest> {
    let full = open(model, now.hours);
    if full <= 0.0 {
        return Vec::new();
    }
    let list = night_stands::of(model);
    let club = nightlife::kind(model) == Kind::Club;
    let mut out = Vec::new();
    for (i, s) in list.iter().enumerate() {
        // Both players of a table and both of a pair come and go together.
        let (group, partner) = match s.role {
            Role::PairA => (i, Some(i + 1)),
            Role::PairB => (i - 1, Some(i - 1)),
            Role::Pool(t, _) => (1000 + t as usize, None),
            _ => (i, None),
        };
        if taken.contains(&i) || partner.is_some_and(|p| taken.contains(&p)) {
            continue;
        }
        let key = mix(seed, group as u64, 1);
        let Some(visit) = visit(s, key, now, full) else {
            continue;
        };
        let person = mix(key, i as u64, visit) >> 16;
        let (clip, since) = does(s, mix(key, i as u64, 5), now.seconds, club);
        out.push(Guest {
            stand: i,
            person,
            clip,
            since: since as f32,
        });
    }
    out
}

/// What a player at stand `i` does: like a guest there, but dancing alone.
pub fn act(model: &str, seed: u64, i: usize, seconds: f64) -> Option<(&'static str, f32)> {
    let mut stand = night_stands::of(model).get(i)?.clone();
    if matches!(stand.role, Role::PairA | Role::PairB) {
        stand.role = Role::Dancer;
    }
    let key = mix(mix(seed, i as u64, 1), i as u64, 5);
    let club = nightlife::kind(model) == Kind::Club;
    let (clip, since) = does(&stand, key, seconds, club);
    Some((clip, since as f32))
}

/// Whether players may use stand `i`: nobody takes over the work there, except at a desk for
/// light or sound.
pub fn for_players(s: &Stand) -> bool {
    if reach(s.art) != Reach::default() {
        return true;
    }
    !matches!(s.role, Role::Staff | Role::Band)
        && !matches!(s.art, "raucher" | "steh" | "waerme" | "feuer")
}

/// Number of the visit somebody pays to stand `s` right now, `None` while it is free.
fn visit(s: &Stand, key: u64, now: Now, full: f32) -> Option<u64> {
    if s.private {
        return None;
    }
    match s.role {
        Role::Staff => return Some(0),
        Role::Band => return (full >= BAND_FROM).then_some(0),
        _ => {}
    }
    let dry = if s.inside {
        1.0
    } else {
        (1.0 - now.rain * 1.5).max(0.0)
    };
    stay(key, now.seconds, share(s.art) * full * dry)
}

/// Number of the visit to the place `key` at `seconds` if somebody is there; `likely`: share
/// of the time (0..1) it is taken.
pub(super) fn stay(key: u64, seconds: f64, likely: f32) -> Option<u64> {
    let long = STAY.0 + f64::from(chance(key, 2, 0)) * STAY.1;
    let n = (seconds / long + f64::from(chance(key, 3, 0))).floor() as i64 as u64;
    (chance(key, 4, n) < likely).then_some(n)
}

/// What the person at stand `s` does, and for how long already.
fn does(s: &Stand, key: u64, t: f64, club: bool) -> (&'static str, f64) {
    let own = f64::from(chance(key, 6, 0)) * 60.0;
    match s.role {
        // Everybody dances to the same beat.
        Role::PairA => return running(PAIR_CLIPS[0], t),
        Role::PairB => return running(PAIR_CLIPS[1], t),
        Role::Dancer => {
            let n = (t + own).div_euclid(DOES * 2.0) as u64;
            let clips = s.clips;
            // The techno step belongs to the clubs; there it is the favourite.
            let k = if club && chance(key, 7, n) < 0.4 {
                clips.len() - 1
            } else {
                (chance(key, 8, n) * (clips.len() - 1) as f32) as usize
            };
            return running(&clips[k], t);
        }
        Role::Pool(table, first) => {
            let at = t + f64::from(table) * 3.1;
            let turn = at.div_euclid(TURN);
            let mine = (turn as i64).rem_euclid(2) == i64::from(first);
            return once_or(s, 0, 1, if mine { at.rem_euclid(TURN) } else { TURN }, t);
        }
        Role::Darts => {
            let at = (t + own).rem_euclid(DART_ROUND);
            let throw = if at < THROW * THROWS {
                at % THROW
            } else {
                THROW
            };
            return once_or(s, 0, 1, throw, t);
        }
        Role::Staff if s.art == "tuersteher" => return running(&s.clips[0], t + own),
        _ => {}
    }
    let at = t + own;
    let n = at.div_euclid(DOES);
    // The first clip is what they do most of the time.
    let k = if chance(key, 9, n as i64 as u64) < 0.5 {
        0
    } else {
        (chance(key, 10, n as i64 as u64) * s.clips.len() as f32) as usize
    };
    once_or(s, k, 0, at.rem_euclid(DOES), at)
}

/// Clip `k` from its start, `gone` seconds ago; a clip that is over (or `rest` itself) gives
/// way to clip `rest`, which runs on with the clock `t`.
fn once_or(s: &Stand, k: usize, rest: usize, gone: f64, t: f64) -> (&'static str, f64) {
    let clip: &'static str = &s.clips[k];
    if clip.ends_with("-loop") {
        return running(clip, t);
    }
    if gone < length(clip) {
        return (clip, gone);
    }
    running(&s.clips[rest], t)
}

pub(super) fn running(clip: &'static str, t: f64) -> (&'static str, f64) {
    (clip, t.rem_euclid(length(clip)))
}

fn length(clip: &str) -> f64 {
    nightlife::clip(clip).map_or(1.0, |c| f64::from(c.dauer))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(seconds: f64) -> Now {
        let hours = (21.0 + seconds / 60.0).rem_euclid(24.0) as f32;
        Now {
            seconds,
            hours,
            rain: 0.0,
        }
    }

    /// The flats above the rooftop bar belong to their owners, players may sit there.
    #[test]
    fn no_guests_in_flats() {
        let m = "nachtleben/rooftop_bar";
        let list = night_stands::of(m);
        let flat = |s: &Stand| s.private;
        assert!(list.iter().filter(|s| flat(s) && for_players(s)).count() >= 12);
        for k in 0..40 {
            for g in guests(m, 5, at(f64::from(k) * 30.0), &[]) {
                assert!(!flat(&list[g.stand]), "{}", g.stand);
            }
        }
        for m in nightlife::models().filter(|&o| o != m) {
            assert!(!night_stands::of(m).iter().any(flat), "{m}");
        }
    }

    #[test]
    fn busy_every_hour_with_staff_guests_and_free_seats() {
        for m in nightlife::models() {
            let list = night_stands::of(m);
            let has_staff = list.iter().any(|s| !s.private && s.role == Role::Staff);
            let player_stands = list.iter().filter(|s| !s.private && for_players(s)).count();
            for h in 0..24 {
                let mut now = at(180.0);
                now.hours = h as f32;
                let people = guests(m, 5, now, &[]);
                if has_staff {
                    assert!(
                        people.iter().any(|g| list[g.stand].role == Role::Staff),
                        "{m} at {h}h has no staff"
                    );
                }
                let guest_count = people
                    .iter()
                    .filter(|g| list[g.stand].role != Role::Staff)
                    .count();
                assert!(
                    guest_count >= 2,
                    "{m} at {h}h has only {guest_count} guests"
                );
                if player_stands > 0 {
                    let taken_player = people
                        .iter()
                        .filter(|g| for_players(&list[g.stand]))
                        .count();
                    assert!(
                        taken_player < player_stands,
                        "{m} at {h}h leaves no free player seats"
                    );
                }
            }
        }
    }

    #[test]
    fn players_sit_dance_and_play_but_do_not_work() {
        let m = "nachtleben/techno_club";
        for (i, s) in night_stands::of(m).iter().enumerate() {
            let (clip, _) = act(m, 5, i, 100.0).unwrap();
            assert!(!clip.contains("paar"), "{clip}");
            assert!(s.clips.iter().any(|c| c == clip));
            assert_eq!(
                for_players(s),
                ["sitz", "tanzflaeche", "dj"].contains(&s.art)
            );
        }
        assert!(act(m, 5, 9999, 1.0).is_none());
    }

    #[test]
    fn rain_empties_the_terrace_only() {
        let m = "nachtleben/brauhaus";
        let mut now = at(120.0);
        now.rain = 1.0;
        let list = guests(m, 5, now, &[]);
        assert!(list.iter().all(|g| night_stands::of(m)[g.stand].inside));
        assert!(list.len() > 10);
    }

    /// The same clock gives the same people; they stay for a while and then others come.
    #[test]
    fn people_stay_and_change() {
        let m = "nachtleben/kneipe_ecke";
        assert_eq!(guests(m, 5, at(77.0), &[]), guests(m, 5, at(77.0), &[]));
        let who = |t: f64| -> Vec<(usize, u64)> {
            let list = guests(m, 5, at(t), &[]);
            list.iter().map(|g| (g.stand, g.person)).collect()
        };
        let (a, b, c) = (who(100.0), who(105.0), who(420.0));
        let same = |x: &[(usize, u64)], y: &[(usize, u64)]| {
            x.iter().filter(|g| y.contains(g)).count() as f32 / x.len() as f32
        };
        assert!(same(&a, &b) > 0.85, "{}", same(&a, &b));
        assert!(same(&a, &c) < 0.4, "{}", same(&a, &c));
        assert_ne!(who(100.0), {
            let list = guests(m, 6, at(100.0), &[]);
            list.iter().map(|g| (g.stand, g.person)).collect::<Vec<_>>()
        });
    }

    #[test]
    fn a_taken_stand_is_free_for_the_player_and_a_pair_stops() {
        let m = "nachtleben/techno_club";
        let stands = night_stands::of(m);
        for (i, stand) in stands.iter().enumerate() {
            let list = guests(m, 9, at(200.0), &[i]);
            assert!(list.iter().all(|g| g.stand != i));
            if stand.role == Role::PairA {
                assert!(list.iter().all(|g| g.stand != i + 1));
            }
        }
    }

    /// Clips run on without jumps: from frame to frame the time grows or a clip starts.
    #[test]
    fn clips_run_without_jumps() {
        for m in nightlife::models() {
            let mut last = guests(m, 3, at(300.0), &[]);
            for k in 1..400 {
                let next = guests(m, 3, at(300.0 + f64::from(k) * 0.1), &[]);
                for g in &next {
                    assert!(g.since >= 0.0 && f64::from(g.since) <= length(g.clip));
                    let Some(p) = last.iter().find(|p| p.stand == g.stand) else {
                        continue;
                    };
                    let one = !g.clip.ends_with("-loop");
                    if p.clip == g.clip && p.person == g.person {
                        let step = f64::from(g.since - p.since).rem_euclid(length(g.clip));
                        assert!((step - 0.1).abs() < 0.03 || one, "{m} {} {step}", g.clip);
                    } else if one && p.person == g.person {
                        assert!(g.since < 0.11, "{m} {} starts at {}", g.clip, g.since);
                    }
                }
                last = next;
            }
        }
    }

    #[test]
    fn pool_players_shoot_in_turn() {
        let m = "nachtleben/billardkneipe";
        let mut shots = 0;
        for k in 0..600 {
            let list = guests(m, 3, at(240.0 + f64::from(k) * 0.2), &[]);
            for table in 0..3u8 {
                let shooting = list.iter().filter(|g| {
                    matches!(night_stands::of(m)[g.stand].role, Role::Pool(t, _) if t == table)
                        && g.clip == "billard_stossen"
                });
                let n = shooting.count();
                assert!(n <= 1);
                shots += n;
            }
        }
        assert!(shots > 100);
    }
}
