//! Weather over time: deterministic from seed and game second. The day is cut
//! into blocks of a few game hours with one situation each; neighbouring blocks
//! blend, clouds come before the rain. Wetness and snow cover integrate the
//! last hours.

use super::einstellung::Einstellung;
use super::lage::{ALLE, Lage, Werte};

/// Game seconds per game hour.
pub const STUNDE: f64 = 60.0;
/// Length of a weather block (game seconds).
pub const BLOCK: f64 = 4.0 * STUNDE;
/// Blend from one situation to the next (game seconds).
pub const UEBERGANG: f64 = 45.0;
/// Chance that a block keeps the situation of the block before.
const BLEIBT: f64 = 0.45;
/// Wetness dries with this time constant, snow melts with this one (game seconds).
const TROCKNEN: f64 = 2.0 * STUNDE;
const SCHMELZEN: f64 = 8.0 * STUNDE;
/// Look-back for wetness and snow cover, step size.
const RUECKBLICK: f64 = 12.0 * STUNDE;
const SCHRITT: f64 = 10.0;

pub fn hash(n: i64, seed: u32, salt: u64) -> f64 {
    let mut x = (n as u64).wrapping_mul(0x9E37_79B9_7F4A_7C15)
        ^ u64::from(seed).wrapping_mul(0xBF58_476D_1CE4_E5B9)
        ^ salt.wrapping_mul(0x94D0_49BB_1331_11EB);
    x ^= x >> 31;
    x = x.wrapping_mul(0x94D0_49BB_1331_11EB);
    x ^= x >> 29;
    (x >> 11) as f64 / (1u64 << 53) as f64
}

fn waehle(gewichte: &[f64; 10], r: f64) -> Lage {
    let sum: f64 = gewichte.iter().sum();
    let mut acc = 0.0;
    for (i, g) in gewichte.iter().enumerate() {
        acc += g / sum;
        if r < acc && *g > 0.0 {
            return ALLE[i];
        }
    }
    ALLE[gewichte.iter().rposition(|g| *g > 0.0).unwrap_or(0)]
}

/// Situation of block [k] (automatic, without manual override).
pub fn block_lage(k: i64, e: &Einstellung, g: &[f64; 10]) -> Lage {
    let mut b = k;
    // Walk back over blocks that keep their predecessor (bounded).
    for _ in 0..8 {
        if hash(b, e.seed, 1) >= BLEIBT {
            break;
        }
        b -= 1;
    }
    waehle(g, hash(b, e.seed, 2))
}

fn smooth(t: f64) -> f64 {
    let t = t.clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// Blend of two situations: clouds and wind lead, rain/snow/lightning follow.
fn blende(a: Werte, b: Werte, t: f64) -> Werte {
    let vor = smooth(t * 1.6);
    let nach = smooth(t * 1.6 - 0.6);
    let mut w = Werte::mix(a, b, nach);
    w.wolken = a.wolken + (b.wolken - a.wolken) * vor;
    w.wind = a.wind + (b.wind - a.wind) * vor;
    w
}

/// Automatic values at [s].
fn automatisch(s: f64, e: &Einstellung, g: &[f64; 10]) -> (Lage, Werte) {
    let k = (s / BLOCK).floor() as i64;
    let jetzt = block_lage(k, e, g);
    let in_block = s - k as f64 * BLOCK;
    if in_block < UEBERGANG {
        let vorher = block_lage(k - 1, e, g);
        let w = blende(vorher.werte(), jetzt.werte(), in_block / UEBERGANG);
        let lage = if in_block < UEBERGANG * 0.5 {
            vorher
        } else {
            jetzt
        };
        return (lage, w);
    }
    (jetzt, jetzt.werte())
}

/// Situation and values at game second [s], manual override included.
pub fn moment(s: f64, e: &Einstellung) -> (Lage, Werte) {
    let g = e.gewichte();
    let (lage, w) = automatisch(s, e, &g);
    let Some(m) = e.manuell else {
        return (lage, w);
    };
    if s < m.ab {
        return (lage, w);
    }
    let ein = smooth((s - m.ab) / UEBERGANG);
    let aus = if m.bis.is_finite() {
        smooth((s - m.bis) / UEBERGANG)
    } else {
        0.0
    };
    let t = ein * (1.0 - aus);
    let gemischt = blende(w, m.lage.werte(), t);
    (if t >= 0.5 { m.lage } else { lage }, gemischt)
}

/// Wetness and snow cover (0..1) at [s] from the last hours.
pub fn decken(s: f64, e: &Einstellung) -> (f64, f64) {
    let mut nass: f64 = 0.0;
    let mut schnee: f64 = 0.0;
    let schritte = (RUECKBLICK / SCHRITT) as i64;
    for i in (0..=schritte).rev() {
        let t = s - i as f64 * SCHRITT;
        if t < 0.0 {
            continue;
        }
        let (_, w) = moment(t, e);
        nass = nass * (-SCHRITT / TROCKNEN).exp() + w.regen * SCHRITT / (0.5 * STUNDE);
        nass = nass.min(1.0);
        let taut = if w.schnee > 0.05 {
            1.0
        } else {
            (-SCHRITT / SCHMELZEN).exp()
        };
        schnee = schnee * taut + w.schnee * SCHRITT / (2.0 * STUNDE);
        schnee = schnee.min(1.0);
    }
    (nass.max(schnee * 0.3), schnee)
}
