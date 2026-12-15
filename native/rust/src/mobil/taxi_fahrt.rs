//! A taxi driving along a route on the right-hand lane: speed by bends ahead, the goal and the
//! free road ahead; the game only shows the pose (`TaxiRideNative`).

use super::netz::{Punkt, abstand, an_stelle};
use super::taxi::yaw_von;

/// Lane offset to the right of the route line where none is given, in m.
pub const SPUR: f64 = super::taxi_weg::SPUR_SONST;
/// Joining the lane from the kerb and pulling over to it take this many metres.
const EINFAEDELN: f64 = 10.0;
const EINPARKEN: f64 = 15.0;
/// The lane line gets a point every this many metres.
const DICHTE: f64 = 2.0;
/// Top speed, slowest speed in a sharp bend, acceleration and braking in m/s and m/s².
const TEMPO: f64 = 12.5;
const KURVE: f64 = 4.0;
const ANFAHREN: f64 = 2.5;
const BREMSEN: f64 = 4.5;
/// Keeps this much room to a car ahead in m.
const LUECKE: f64 = 5.0;
/// Bends are looked at this far ahead, in steps of [`SCHAU_STEP`] m.
const SCHAU: f64 = 36.0;
const SCHAU_STEP: f64 = 4.0;
/// The heading follows the line this far ahead in m.
const DEICHSEL: f64 = 3.5;
/// Closer than this to the end of the line and slow counts as arrived.
const ZIEL_M: f64 = 0.4;

#[derive(Clone, Debug, Default)]
pub struct TaxiFahrt {
    pub linie: Vec<Punkt>,
    kum: Vec<f64>,
    pub s: f64,
    pub tempo: f64,
}

impl TaxiFahrt {
    /// From `start` (the taxi's spot) along the roadway line `punkte` on the lane `spuren`
    /// (offset per point); with `rand` ≥ 0 it pulls over to that offset at the end. The taxi
    /// joins the lane over [`EINFAEDELN`] m instead of turning towards its nearest point.
    pub fn neu(start: Punkt, punkte: &[Punkt], spuren: &[f64], rand: f64) -> Self {
        let spur = spurlinie(punkte, spuren, rand);
        let mut kum_spur = vec![0.0];
        for w in spur.windows(2) {
            kum_spur.push(kum_spur.last().unwrap_or(&0.0) + abstand(w[0], w[1]));
        }
        let naechst = (0..spur.len())
            .min_by(|&a, &b| abstand(spur[a], start).total_cmp(&abstand(spur[b], start)))
            .unwrap_or(0);
        let mut ab = naechst;
        if spur.get(naechst).is_some_and(|p| abstand(*p, start) > 0.5) {
            let ziel = kum_spur[naechst] + EINFAEDELN;
            ab = (naechst..spur.len())
                .find(|&k| kum_spur[k] >= ziel)
                .unwrap_or(spur.len().saturating_sub(1));
        }
        let mut linie = vec![start];
        linie.extend_from_slice(&spur[ab.min(spur.len())..]);
        linie.dedup_by(|a, b| abstand(*a, *b) < 0.05);
        let mut kum = vec![0.0];
        for w in linie.windows(2) {
            kum.push(kum.last().unwrap_or(&0.0) + abstand(w[0], w[1]));
        }
        Self {
            linie,
            kum,
            s: 0.0,
            tempo: 0.0,
        }
    }

    pub fn laenge(&self) -> f64 {
        *self.kum.last().unwrap_or(&0.0)
    }

    pub fn an(&self, s: f64) -> Punkt {
        an_stelle(&self.linie, s.clamp(0.0, self.laenge()))
    }

    /// Heading (Godot yaw) at `s`.
    pub fn richtung(&self, s: f64) -> f64 {
        let (a, b) = (self.an(s - 0.5), self.an(s + DEICHSEL));
        if abstand(a, b) < 1e-6 {
            let n = self.linie.len();
            if n < 2 {
                return 0.0;
            }
            let (p, q) = (self.linie[n - 2], self.linie[n - 1]);
            return yaw_von((q.0 - p.0, q.1 - p.1));
        }
        yaw_von((b.0 - a.0, b.1 - a.1))
    }

    /// Highest speed allowed now: bends ahead, the end of the line and `frei` m of free road.
    fn erlaubt(&self, frei: f64) -> f64 {
        let rest = self.laenge() - self.s;
        let mut v = TEMPO.min((2.0 * BREMSEN * rest.max(0.0)).sqrt());
        v = v.min((2.0 * BREMSEN * (frei - LUECKE).max(0.0)).sqrt());
        let jetzt = self.richtung(self.s);
        let mut d = SCHAU_STEP;
        while d <= SCHAU && self.s + d < self.laenge() {
            let dreh = winkel(jetzt, self.richtung(self.s + d)).abs();
            let kurve = (TEMPO - (TEMPO - KURVE) * (dreh / std::f64::consts::FRAC_PI_2))
                .clamp(KURVE, TEMPO);
            v = v.min((kurve * kurve + 2.0 * BREMSEN * (d - SCHAU_STEP)).sqrt());
            d += SCHAU_STEP;
        }
        v
    }

    /// One step of `dt` s with `frei` m of road free ahead; true once arrived.
    pub fn schritt(&mut self, dt: f64, frei: f64) -> bool {
        let ziel = self.erlaubt(frei);
        self.tempo = if self.tempo < ziel {
            (self.tempo + ANFAHREN * dt).min(ziel)
        } else {
            (self.tempo - BREMSEN * 1.5 * dt).max(ziel)
        };
        self.s = (self.s + self.tempo * dt).min(self.laenge());
        self.angekommen()
    }

    pub fn angekommen(&self) -> bool {
        self.laenge() - self.s < ZIEL_M && self.tempo < 0.5
    }
}

/// Signed difference b − a of two angles in (−π, π].
fn winkel(a: f64, b: f64) -> f64 {
    let tau = std::f64::consts::TAU;
    (b - a + std::f64::consts::PI).rem_euclid(tau) - std::f64::consts::PI
}

/// `punkte` resampled every [`DICHTE`] m and shifted to the right by the offset `spuren`
/// (per point, interpolated); with `rand` ≥ 0 the last [`EINPARKEN`] m ease over to `rand`.
pub fn spurlinie(punkte: &[Punkt], spuren: &[f64], rand: f64) -> Vec<Punkt> {
    let spur_bei = |i: usize| *spuren.get(i).unwrap_or(&SPUR);
    let mut dicht: Vec<(Punkt, f64)> = Vec::new();
    for (i, w) in punkte.windows(2).enumerate() {
        let n = (abstand(w[0], w[1]) / DICHTE).ceil().max(1.0) as usize;
        for k in 0..n {
            let t = k as f64 / n as f64;
            let p = (
                w[0].0 + (w[1].0 - w[0].0) * t,
                w[0].1 + (w[1].1 - w[0].1) * t,
            );
            dicht.push((p, spur_bei(i) + (spur_bei(i + 1) - spur_bei(i)) * t));
        }
    }
    if let Some(&last) = punkte.last() {
        dicht.push((last, spur_bei(punkte.len() - 1)));
    }
    if dicht.len() < 2 {
        return dicht.iter().map(|d| d.0).collect();
    }
    let mut kum = vec![0.0];
    for w in dicht.windows(2) {
        kum.push(kum.last().unwrap_or(&0.0) + abstand(w[0].0, w[1].0));
    }
    let gesamt = *kum.last().unwrap_or(&0.0);
    let n = dicht.len();
    (0..n)
        .map(|i| {
            let (a, b) = (dicht[i.saturating_sub(1)].0, dicht[(i + 1).min(n - 1)].0);
            let len = abstand(a, b).max(1e-9);
            // Right of (dx, dz) in Godot's xz plane, seen from above: (−dz, dx).
            let normale = (-(b.1 - a.1) / len, (b.0 - a.0) / len);
            let mut off = dicht[i].1;
            if rand >= 0.0 {
                let t = ((kum[i] - (gesamt - EINPARKEN)) / EINPARKEN).clamp(0.0, 1.0);
                off += (rand - off) * t * t * (3.0 - 2.0 * t);
            }
            let p = dicht[i].0;
            (p.0 + normale.0 * off, p.1 + normale.1 * off)
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn gerade() -> TaxiFahrt {
        TaxiFahrt::neu(
            (-SPUR, 0.0),
            &[(0.0, 0.0), (0.0, 200.0)],
            &[SPUR, SPUR],
            -1.0,
        )
    }

    #[test]
    fn keeps_to_the_right_lane() {
        // Driving towards +z the right-hand side is −x.
        let r = spurlinie(&[(0.0, 0.0), (0.0, 10.0)], &[SPUR, SPUR], -1.0);
        assert!(r.iter().all(|p| (p.0 + SPUR).abs() < 1e-9), "{r:?}");
        let f = gerade();
        assert!((f.an(50.0).0 + SPUR).abs() < 1e-6);
        assert!(f.richtung(50.0).abs() < 1e-6, "+z is yaw 0");
    }

    #[test]
    fn pulls_over_smoothly_and_joins_without_a_sharp_turn() {
        let r = spurlinie(&[(0.0, 0.0), (0.0, 60.0)], &[2.0, 2.0], 2.9);
        let ende = r[r.len() - 1];
        assert!((ende.0 + 2.9).abs() < 1e-6, "at the kerb: {ende:?}");
        for w in r.windows(2) {
            let quer = (w[1].0 - w[0].0).abs();
            assert!(quer < 0.4, "no jump sideways: {w:?}");
        }
        // From the kerb beside the start, the taxi joins over several metres.
        let f = TaxiFahrt::neu((-3.3, 0.0), &[(0.0, 0.0), (0.0, 60.0)], &[2.0, 2.0], -1.0);
        let dreh = f.richtung(0.0).abs();
        assert!(dreh < 0.25, "gentle merge, not a turn: {dreh}");
    }

    #[test]
    fn drives_up_to_speed_and_stops_at_the_end() {
        let mut f = gerade();
        let mut zeit = 0.0;
        let mut spitze: f64 = 0.0;
        while !f.schritt(1.0 / 60.0, f64::INFINITY) {
            zeit += 1.0 / 60.0;
            spitze = spitze.max(f.tempo);
            assert!(zeit < 60.0, "never arrived");
        }
        assert!((spitze - TEMPO).abs() < 0.1, "{spitze}");
        let ende = f.an(f.s);
        assert!(abstand(ende, (-SPUR, 200.0)) < 0.5, "{ende:?}");
    }

    #[test]
    fn brakes_behind_a_car_and_for_bends() {
        let mut f = gerade();
        for _ in 0..600 {
            f.schritt(1.0 / 60.0, 30.0 - f.s.min(30.0) + LUECKE);
        }
        assert!(f.s < 31.0 && f.tempo < 0.5, "{} {}", f.s, f.tempo);
        let eck_pts = [(0.0, 0.0), (0.0, 100.0), (100.0, 100.0)];
        let mut eck = TaxiFahrt::neu((-SPUR, 0.0), &eck_pts, &[SPUR; 3], -1.0);
        eck.s = 100.0;
        let v = eck.erlaubt(f64::INFINITY);
        assert!(v < TEMPO * 0.75, "slows down before the corner: {v}");
    }
}
