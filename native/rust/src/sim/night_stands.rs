//! The places in a pub, bar or club that one person takes: the points of use of
//! [`nightlife`], with a dance floor split into spots for single dancers and pairs.

use std::collections::BTreeMap;
use std::sync::LazyLock;

use super::nightlife::{self, looks};

/// Who stands there.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Role {
    /// Works there while the house is open.
    Staff,
    /// Plays on the stage once it has filled up.
    Band,
    Guest,
    Dancer,
    /// Dances with the partner on the next stand (a leads).
    PairA,
    PairB,
    /// Player at pool table `n`, shooting in turn with the other one.
    Pool(u8, bool),
    /// Throws darts.
    Darts,
}

#[derive(Clone, Debug)]
pub struct Stand {
    pub art: &'static str,
    pub role: Role,
    pub inside: bool,
    /// In a flat of the house: only players sit there.
    pub private: bool,
    /// Feet (model coordinates) and turn in degrees, 0 looks to the front.
    pub pos: [f32; 3],
    pub rot: f32,
    /// Seat cushion height in model space (0 if none).
    pub seat_y: f32,
    pub clips: &'static [String],
}

/// Distance between dancers (m), how far they stand off the grid, most per floor, and
/// every how many spots a pair dances, this far apart.
const DANCE_GAP: f32 = 1.35;
const DANCE_OFF: f32 = 0.28;
const DANCE_MOST: usize = 22;
const PAIR_EVERY: usize = 6;
const PAIR_GAP: f32 = 0.6;
/// Points of use around one pool table.
const PER_TABLE: usize = 6;
pub const PAIR_CLIPS: [&str; 2] = ["tanzen_paar_a-loop", "tanzen_paar_b-loop"];

static ALL: LazyLock<BTreeMap<&'static str, Vec<Stand>>> =
    LazyLock::new(|| nightlife::models().map(|m| (m, build(m))).collect());

/// All stands of `model`; empty for other models. The index of a stand is its number for
/// the server and every player.
pub fn of(model: &str) -> &'static [Stand] {
    ALL.get(model).map_or(&[], Vec::as_slice)
}

/// Even spread of numbers over 0..1.
pub fn chance(a: u64, b: u64, c: u64) -> f32 {
    (mix(a, b, c) >> 40) as f32 / (1u64 << 24) as f32
}

pub fn mix(a: u64, b: u64, c: u64) -> u64 {
    let mut h = 0x9e37_79b9_7f4a_7c15u64;
    for v in [a, b, c] {
        h = (h ^ v).wrapping_mul(0xbf58_476d_1ce4_e5b9);
        h ^= h >> 29;
        h = h.wrapping_mul(0x94d0_49bb_1331_11eb);
        h ^= h >> 32;
    }
    h
}

fn role(art: &str) -> Option<Role> {
    Some(match art {
        "theke" | "kasse" | "koch" | "dj" | "tuersteher" | "garderobe" | "steuerstand"
        | "lichtpult" | "tonpult" => Role::Staff,
        "gitarre" | "schlagzeug" | "mikro" | "klavier" => Role::Band,
        "barhocker" | "sitz" | "sofa" | "liege" | "steh" | "raucher" | "waerme" | "feuer" => {
            Role::Guest
        }
        "dart" => Role::Darts,
        _ => return None,
    })
}

fn build(model: &'static str) -> Vec<Stand> {
    let mut out = Vec::new();
    let mut shots = 0;
    for s in nightlife::house(model).map_or(&[][..], |h| &h.punkte) {
        let stand = |role, pos, rot| Stand {
            art: &s.art,
            role,
            inside: s.innen,
            private: s.privat,
            pos,
            rot,
            seat_y: s.hoehe,
            clips: &s.clips,
        };
        if s.art == "tanzflaeche" {
            dance_floor(s, &mut out);
        } else if s.art == "billard_stoss" {
            // The first point and the one across the table belong to the two players.
            let (table, at) = (shots / PER_TABLE, shots % PER_TABLE);
            shots += 1;
            if at == 0 || at == PER_TABLE / 2 {
                out.push(stand(Role::Pool(table as u8, at == 0), s.pos, s.rot));
            }
        } else if let Some(r) = role(&s.art).filter(|_| !s.clips.is_empty()) {
            out.push(stand(r, s.pos, s.rot));
        }
    }
    out
}

fn dance_floor(s: &'static nightlife::Spot, out: &mut Vec<Stand>) {
    let (f, first) = (looks(s.rot), out.len());
    let side = [-f[1], f[0]];
    let columns = ((s.breite / DANCE_GAP) as usize).max(1);
    let rows = ((s.tiefe / DANCE_GAP) as usize).max(1);
    // On a big floor the dancers are spread evenly, not all in one corner.
    let all = columns * rows;
    let most = all.min(DANCE_MOST);
    for n in 0..most {
        let k = n * all / most;
        let off = |c: u64| (chance(k as u64, c, 7) - 0.5) * 2.0 * DANCE_OFF;
        let a = ((k % columns) as f32 + 0.5) * s.breite / columns as f32 - s.breite * 0.5 + off(1);
        let b = ((k / columns) as f32 + 0.5) * s.tiefe / rows as f32 - s.tiefe * 0.5 + off(2);
        let at = [
            s.pos[0] + side[0] * a + f[0] * b,
            s.pos[1],
            s.pos[2] + side[1] * a + f[1] * b,
        ];
        let mut push = |role, pos, rot| {
            out.push(Stand {
                art: &s.art,
                role,
                inside: s.innen,
                private: s.privat,
                pos,
                rot,
                seat_y: 0.0,
                clips: &s.clips,
            });
        };
        if n % PAIR_EVERY == PAIR_EVERY - 1 {
            let turn = chance(k as u64, 3, 7) * 360.0;
            let d = looks(turn);
            let half = PAIR_GAP * 0.5;
            let step = |w: f32| [at[0] + d[0] * w, at[1], at[2] + d[1] * w];
            push(Role::PairA, step(-half), turn);
            push(Role::PairB, step(half), turn + 180.0);
        } else {
            // Most look to the stage, some to their friends.
            let turn = (chance(k as u64, 4, 7) - 0.5) * 150.0;
            push(Role::Dancer, at, s.rot + turn);
        }
    }
    debug_assert!(out.len() > first);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn stands_of_every_house() {
        for m in nightlife::models() {
            let list = of(m);
            assert!(list.len() > 15, "{m}: {}", list.len());
            assert!(list.iter().any(|s| s.role == Role::Staff), "{m}");
            for (i, s) in list.iter().enumerate() {
                if s.role == Role::PairA {
                    assert_eq!(list[i + 1].role, Role::PairB, "{m}");
                }
            }
        }
        assert!(of("haeuser/wohnhaus").is_empty());
        let pool = of("nachtleben/billardkneipe");
        let players = pool.iter().filter(|s| matches!(s.role, Role::Pool(..)));
        assert_eq!(players.count(), 18, "two at each of nine tables");
    }

    #[test]
    fn dancers_keep_to_the_floor_and_apart() {
        for m in [
            "nachtleben/techno_club",
            "nachtleben/livemusik",
            nightlife::SHIP,
        ] {
            for f in &nightlife::house(m).unwrap().punkte {
                if f.art != "tanzflaeche" {
                    continue;
                }
                let on: Vec<_> = of(m)
                    .iter()
                    .filter(|s| s.art == "tanzflaeche" && (s.pos[1] - f.pos[1]).abs() < 0.1)
                    .collect();
                let room = f.breite * f.tiefe / (DANCE_GAP * DANCE_GAP);
                let least = (room * 0.4).min(10.0) as usize;
                assert!(on.len() >= least.max(1), "{m} {}", on.len());
                for (i, a) in on.iter().enumerate() {
                    for b in &on[i + 1..] {
                        let d = (a.pos[0] - b.pos[0]).hypot(a.pos[2] - b.pos[2]);
                        assert!(d > 0.45, "{m}: {d}");
                    }
                }
            }
        }
    }
}
