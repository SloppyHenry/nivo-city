//! Character of a person, of their dog and of a driver, all from the id: no state to
//! store or send, the same on host and guest, the same after every reload.
//! Who knows whom also follows from the pair of ids.

/// Walking tempo: hurried people overtake and never stop on the way, strollers look at
/// shop windows and sit down more often.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Tempo {
    Hurried,
    Normal,
    Stroller,
}

/// Shares of hurried people and strollers (the rest walk normally).
const HURRIED: f32 = 0.2;
const STROLLER: f32 = 0.22;
/// Speed factor per tempo.
const HURRIED_SPEED: f64 = 1.12;
const STROLLER_SPEED: f64 = 0.86;
/// Share of all pairs of people who know each other.
pub const KNOWN_SHARE: f32 = 0.06;

#[derive(Clone, Copy, Debug)]
pub struct Traits {
    pub tempo: Tempo,
    /// 0 keeps to themselves .. 1 chats with anyone they know.
    pub social: f32,
    /// 0 gets impatient at once .. 1 waits calmly.
    pub patience: f32,
    /// Lateral lane on the sidewalk (m, right of the walking direction positive).
    pub lane: f32,
    /// How far (m) before a corner this person starts turning.
    pub cut: f32,
}

/// Mixes `x` with `salt` into 64 well spread bits (splitmix64).
pub fn hash(x: u64, salt: u64) -> u64 {
    let mut z = x
        .wrapping_add(salt.wrapping_mul(0x9E37_79B9_7F4A_7C15))
        .wrapping_add(0x9E37_79B9_7F4A_7C15);
    z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
    z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
    z ^ (z >> 31)
}

/// A number 0..1 from `id` and `salt`.
pub fn unit(id: i64, salt: u64) -> f32 {
    (hash(id as u64, salt) >> 40) as f32 / (1u64 << 24) as f32
}

/// The character of person `id`.
pub fn of(id: i64) -> Traits {
    let t = unit(id, 1);
    let tempo = if t < HURRIED {
        Tempo::Hurried
    } else if t > 1.0 - STROLLER {
        Tempo::Stroller
    } else {
        Tempo::Normal
    };
    Traits {
        tempo,
        social: unit(id, 2),
        patience: unit(id, 3),
        lane: (unit(id, 4) * 2.0 - 1.0) * 0.55,
        cut: 0.25 + unit(id, 5) * 0.45,
    }
}

impl Traits {
    pub fn speed_factor(&self) -> f64 {
        match self.tempo {
            Tempo::Hurried => HURRIED_SPEED,
            Tempo::Normal => 1.0,
            Tempo::Stroller => STROLLER_SPEED,
        }
    }

    pub fn hurried(&self) -> bool {
        self.tempo == Tempo::Hurried
    }

    pub fn stroller(&self) -> bool {
        self.tempo == Tempo::Stroller
    }
}

/// Whether `a` and `b` know each other (always the same pairs).
pub fn know(a: i64, b: i64) -> bool {
    if a == b {
        return false;
    }
    let (lo, hi) = (a.min(b) as u64, a.max(b) as u64);
    let u = (hash(lo.wrapping_mul(0x1_0000_0001) ^ hi, 7) >> 40) as f32 / (1u64 << 24) as f32;
    u < KNOWN_SHARE
}

/// Character of a dog.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum DogKind {
    /// Sniffs at everything and pulls toward other dogs.
    Curious,
    /// Hardly looks up.
    Calm,
    /// Barks at other dogs.
    Yapper,
}

/// The dog of person `id`.
pub fn dog(id: i64) -> DogKind {
    match unit(id, 11) {
        u if u < 0.45 => DogKind::Curious,
        u if u < 0.75 => DogKind::Calm,
        _ => DogKind::Yapper,
    }
}

/// Character of a driver: wanted share of the speed limit, time gap (s), standstill
/// gap (m), comfortable acceleration and braking (m/s²), reaction delay (s).
#[derive(Clone, Copy, Debug)]
pub struct Drive {
    pub desire: f64,
    pub headway: f64,
    pub gap: f64,
    pub accel: f64,
    pub brake: f64,
    pub react: f64,
}

/// The driver of car `id`.
pub fn driver(id: i64) -> Drive {
    let u = |s: u64| unit(id, 20 + s) as f64;
    Drive {
        desire: 0.8 + 0.28 * u(1),
        headway: 0.9 + 0.8 * u(2),
        gap: 0.4 + 0.8 * u(3),
        accel: 1.6 + 1.2 * u(4),
        brake: 2.2 + 0.8 * u(5),
        react: 0.2 + 0.4 * u(6),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn traits_are_spread_and_stable() {
        let all: Vec<Traits> = (0..1000).map(of).collect();
        let hurried = all.iter().filter(|t| t.hurried()).count();
        let strollers = all.iter().filter(|t| t.stroller()).count();
        assert!((150..250).contains(&hurried), "{hurried}");
        assert!((170..270).contains(&strollers), "{strollers}");
        assert_eq!(of(42).lane, of(42).lane);
        assert!(all.iter().all(|t| t.lane.abs() <= 0.55));
    }

    #[test]
    fn a_few_pairs_know_each_other_both_ways() {
        let mut known = 0;
        for a in 0..100 {
            for b in 0..100 {
                assert_eq!(know(a, b), know(b, a));
                known += know(a, b) as usize;
            }
        }
        let share = known as f32 / 9900.0;
        assert!((0.04..0.08).contains(&share), "{share}");
    }

    #[test]
    fn drivers_differ_within_bounds() {
        let d: Vec<Drive> = (0..200).map(driver).collect();
        assert!(d.iter().all(|d| (0.8..=1.08).contains(&d.desire)));
        let min = d.iter().map(|d| d.desire).fold(9.0, f64::min);
        let max = d.iter().map(|d| d.desire).fold(0.0, f64::max);
        assert!(max - min > 0.2);
    }
}
