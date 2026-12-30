//! Lightning strikes: a pure function of the game clock and the weather settings, so every
//! player sees and hears the same strike at the same place. What a strike is like for one
//! listener (delay, brightness) follows from the distance.

use super::einstellung::Einstellung;
use super::verlauf::{hash, moment};

/// Mean gap between two strikes at full thunderstorm (s).
pub const MITTLERE_PAUSE: f64 = 6.0;
/// The clock is cut into slots of this length (s), each with one strike at most.
const FACH: f64 = 0.5;
/// Strikes fall within this radius around the middle of the map (m).
pub const RADIUS: f64 = 4500.0;
/// Speed of sound (m/s).
pub const SCHALL: f64 = 343.0;
/// At this distance a flash lights the sky half as bright (m).
const HALB_HELL: f64 = 2200.0;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Blitz {
    /// Game second of the strike.
    pub zeit: f64,
    pub x: f64,
    pub z: f64,
    /// 0.55 to 1.
    pub staerke: f64,
    /// Everything random about its thunder follows from this.
    pub keim: u32,
}

impl Blitz {
    pub fn entfernung(&self, x: f64, z: f64) -> f64 {
        (self.x - x).hypot(self.z - z)
    }
}

/// Seconds the thunder needs over [entfernung] meters.
pub fn verzoegerung(entfernung: f64) -> f64 {
    entfernung / SCHALL
}

/// Brightness 0..1 of a flash of [staerke] seen from [entfernung] meters.
pub fn helligkeit(staerke: f64, entfernung: f64) -> f64 {
    staerke / (1.0 + (entfernung / HALB_HELL).powi(2))
}

fn im_fach(k: i64, e: &Einstellung) -> Option<Blitz> {
    let zeit = (k as f64 + hash(k, e.seed, 41)) * FACH;
    let chance = moment(zeit, e).1.blitze * FACH / MITTLERE_PAUSE;
    if hash(k, e.seed, 42) >= chance {
        return None;
    }
    // Evenly over the radius, not the area: some strikes come close.
    let r = RADIUS * hash(k, e.seed, 43);
    let w = std::f64::consts::TAU * hash(k, e.seed, 44);
    Some(Blitz {
        zeit,
        x: r * w.cos(),
        z: r * w.sin(),
        staerke: 0.55 + 0.45 * hash(k, e.seed, 45),
        keim: (hash(k, e.seed, 46) * f64::from(u32::MAX)) as u32,
    })
}

/// All strikes after [von] up to and including [bis], in order.
pub fn blitze(von: f64, bis: f64, e: &Einstellung) -> Vec<Blitz> {
    if bis <= von || bis < 0.0 {
        return Vec::new();
    }
    let erstes = (von.max(0.0) / FACH).floor() as i64;
    let letztes = (bis / FACH).floor() as i64;
    (erstes..=letztes)
        .filter_map(|k| im_fach(k, e))
        .filter(|b| b.zeit > von && b.zeit <= bis)
        .collect()
}
