//! Who sits on the chairs and benches of ordinary houses (town halls, schools, churches …):
//! like [`super::night_guests`] a pure function of the house and the clock, so the server and
//! every player see the same people. The places themselves come from the model
//! (`plaetze_json`); nobody but players lies on beds, and homes stay empty.

use super::night_guests::{Guest, running, stay};
use super::night_stands::{chance, mix};

/// Clip of everybody who sits there.
pub const CLIP: &str = "sitzen-loop";
/// Clip on seats of kind [`RECLINED`].
pub const RECLINE_CLIP: &str = "sonnenliege-loop";
/// Kinds of places: nobody sits there, a seat, one to recline on.
const SEAT: u8 = 1;
const RECLINED: u8 = 2;
/// Model groups open to the public.
const PUBLIC: [&str; 14] = [
    "aemter",
    "bonn_kirchen",
    "bonn_wahrzeichen",
    "bonn_wahrzeichen2",
    "bonn_wahrzeichen_p2",
    "campus",
    "freizeit",
    "justiz",
    "koeln_kirchen",
    "koeln_wahrzeichen",
    "kulturmeile",
    "oeffentlich",
    "stadtbauten",
    "wahrzeichen",
];
/// Share of the seats taken by day and in the evening.
const DAY: f32 = 0.35;
const EVENING: f32 = 0.15;

/// Cinemas fill when the others close: share taken in the afternoon, evening and late.
const CINEMAS: [&str; 2] = ["freizeit/xxl_kino", "freizeit/autokino"];
const MATINEE: f32 = 0.12;
const PRIME_TIME: f32 = 0.3;
const LATE_SHOW: f32 = 0.1;

fn cinema(hours: f32) -> f32 {
    match hours {
        h if (13.0..18.0).contains(&h) => MATINEE,
        h if (18.0..23.0).contains(&h) => PRIME_TIME,
        h if !(2.0..23.0).contains(&h) => LATE_SHOW,
        _ => 0.0,
    }
}

/// Share of the seats in `model` ("group/name") taken at `hours`; 0 = closed or a home.
pub fn open(model: &str, hours: f32) -> f32 {
    if CINEMAS.contains(&model) {
        return cinema(hours);
    }
    let group = model.split('/').next().unwrap_or("");
    if !PUBLIC.contains(&group) {
        return 0.0;
    }
    match hours {
        h if (8.0..18.0).contains(&h) => DAY,
        h if (18.0..22.0).contains(&h) => EVENING,
        _ => 0.0,
    }
}

/// The people in the house `seed`, `full` as from [`open`]. `seats`: the kind of every
/// place; `taken`: places used by players.
pub fn guests(seats: &[u8], seed: u64, full: f32, seconds: f64, taken: &[usize]) -> Vec<Guest> {
    if full <= 0.0 {
        return Vec::new();
    }
    let mut out = Vec::new();
    for (i, kind) in seats
        .iter()
        .enumerate()
        .filter(|(_, s)| matches!(**s, SEAT | RECLINED))
    {
        let key = mix(seed, i as u64, 21);
        let Some(visit) = stay(key, seconds, full).filter(|_| !taken.contains(&i)) else {
            continue;
        };
        let clip = if *kind == RECLINED {
            RECLINE_CLIP
        } else {
            CLIP
        };
        let (clip, since) = running(clip, seconds + f64::from(chance(key, 6, 0)) * 60.0);
        out.push(Guest {
            stand: i,
            person: mix(key, i as u64, visit) >> 16,
            clip,
            since: since as f32,
        });
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn public_houses_fill_by_day_and_homes_never() {
        for h in 0..24 {
            assert_eq!(open("villen/villa_modern", h as f32), 0.0);
        }
        assert!(open("oeffentlich/schule", 10.0) > open("oeffentlich/schule", 20.0));
        assert_eq!(open("oeffentlich/schule", 3.0), 0.0);
    }

    #[test]
    fn cinemas_are_full_in_the_evening_and_people_recline_there() {
        let at = |h| open("freizeit/xxl_kino", h);
        assert!(at(20.0) > at(15.0) && at(0.5) > 0.0);
        assert_eq!((at(4.0), at(10.0)), (0.0, 0.0));
        let clips = |kind: u8| -> Vec<&str> {
            let list = guests(&[kind; 80], 7, PRIME_TIME, 500.0, &[]);
            list.iter().map(|g| g.clip).collect()
        };
        assert!(!clips(1).is_empty() && !clips(2).is_empty());
        assert_ne!(clips(1)[0], clips(2)[0]);
        assert!(clips(0).is_empty());
    }

    #[test]
    fn some_seats_are_taken_no_beds_and_none_of_players() {
        let seats: Vec<u8> = (0..200).map(|i| u8::from(i % 4 != 0)).collect();
        let all = guests(&seats, 7, DAY, 500.0, &[]);
        assert!((30..80).contains(&all.len()), "{}", all.len());
        assert!(all.iter().all(|g| g.stand % 4 != 0));
        let mine = all[0].stand;
        let rest = guests(&seats, 7, DAY, 500.0, &[mine]);
        assert_eq!(rest.len(), all.len() - 1);
        assert_eq!(
            all,
            guests(&seats, 7, DAY, 500.0, &[]),
            "same for everybody"
        );
        assert!(guests(&seats, 7, 0.0, 500.0, &[]).is_empty());
    }

    #[test]
    fn people_stay_a_while() {
        let seats = [1u8; 100];
        let who = |t: f64| -> Vec<(usize, u64)> {
            let list = guests(&seats, 3, DAY, t, &[]);
            list.iter().map(|g| (g.stand, g.person)).collect()
        };
        let (a, b, c) = (who(100.0), who(103.0), who(700.0));
        let same = |y: &[(usize, u64)]| a.iter().filter(|g| y.contains(g)).count();
        assert!(same(&b) * 10 >= a.len() * 9);
        assert!(same(&c) * 5 <= a.len());
    }
}
