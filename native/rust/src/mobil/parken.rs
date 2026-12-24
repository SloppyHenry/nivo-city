//! Parked cars: kerbside spots chosen from the road network, the same on every client and the
//! server. Each spot gets a fixed rank; whether a car stands there depends on the road class
//! and the hour, so residential streets fill up at night and main roads by day.
//!
//! Spots keep clear of junctions (and their crosswalks), charging stations, taxi stands and
//! marked stops, of bends, and of places where another road passes (bridges and underpasses),
//! so the height of the one road below is always the right one.

use serde::Serialize;

use super::netz::{Netz, Punkt, abstand, an_stelle};
use super::taxi::yaw_von;

/// Spacing of the spots along the kerb in m.
pub const ABSTAND_PLATZ: f64 = 6.5;
/// Centre of a parked car beyond the roadway edge in m: as little on the sidewalk as the
/// outer lane allows (on an 8 m street cars still pass without swerving, `swerve::CLEAR`).
pub const AM_RAND: f64 = 0.1;
/// Clearance to a junction node (beyond the widest crossing road's half width) in m.
const KREUZUNG: f64 = 9.0;
/// Clearance to a dead end or a plain bend node in m.
const ENDE: f64 = 5.0;
/// Clearance to stations, taxi stands and stops in m.
const FREI_UM: f64 = 14.0;
/// Clearance of another road's edge in m (crossing roads, bridges, parallel roads).
const ANDERE_STRASSE: f64 = 2.5;
/// Largest heading change over one car length (radians, about 12°).
const MAX_KNICK: f64 = 0.21;
/// Classes with kerbside parking: main road, boulevard, collector, grid street.
const PARK_KLASSEN: [i64; 4] = [0, 1, 2, 3];
/// Most spots of a map (against huge maps).
const MAX_PLAETZE: usize = 20_000;
/// Grid cell for the road lookup in m.
const ZELLE: f64 = 32.0;

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Stellplatz {
    pub x: f64,
    pub z: f64,
    /// Facing along the kerb (Godot car yaw: 0 drives towards +z).
    pub yaw: f64,
    /// Road class of the edge.
    pub k: i64,
    /// Fixed rank 0..1: occupied while it is below the share of class and hour.
    pub r: f64,
    /// Further fixed number for model and colour.
    pub art: u32,
}

/// Share of occupied spots per class (main, boulevard, collector, grid) by day and at night.
const ANTEIL_TAG: [f64; 4] = [0.30, 0.35, 0.40, 0.45];
const ANTEIL_NACHT: [f64; 4] = [0.15, 0.20, 0.45, 0.60];

/// Share of occupied spots of class `k` at hour `stunde` (0..24): day 7–19 o'clock, night
/// otherwise, a two-hour blend in between.
pub fn anteil(k: i64, stunde: f64) -> f64 {
    let i = PARK_KLASSEN.iter().position(|&c| c == k).unwrap_or(3);
    let h = stunde.rem_euclid(24.0);
    let tag = if (7.0..=19.0).contains(&h) {
        1.0
    } else if (5.0..7.0).contains(&h) {
        (h - 5.0) / 2.0
    } else if h > 19.0 && h < 21.0 {
        (21.0 - h) / 2.0
    } else {
        0.0
    };
    ANTEIL_NACHT[i] + (ANTEIL_TAG[i] - ANTEIL_NACHT[i]) * tag
}

/// Server setting `parken_dichte`: the highest share of occupied spots in percent (grid streets at
/// night); the shares above are scaled to it, at most every spot.
pub const STANDARD_DICHTE: f64 = 60.0;

/// [`anteil`] at the server's density `dichte` (percent, 0..100).
pub fn anteil_bei(k: i64, stunde: f64, dichte: f64) -> f64 {
    let d = if dichte.is_finite() {
        dichte.clamp(0.0, 100.0)
    } else {
        STANDARD_DICHTE
    };
    (anteil(k, stunde) * d / STANDARD_DICHTE).min(1.0)
}

/// Free at every hour at density `dichte`: a tow target no parked car takes.
pub fn nie_belegt(p: &Stellplatz, dichte: f64) -> bool {
    (0..24).all(|h| p.r >= anteil_bei(p.k, f64::from(h), dichte))
}

pub fn belegt(p: &Stellplatz, stunde: f64, dichte: f64) -> bool {
    p.r < anteil_bei(p.k, stunde, dichte)
}

/// Fixed hash (SplitMix64) of the map position, so edits elsewhere keep a spot's car.
fn mischen(mut v: u64) -> u64 {
    v = v.wrapping_add(0x9E37_79B9_7F4A_7C15);
    v = (v ^ (v >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
    v = (v ^ (v >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
    v ^ (v >> 31)
}

fn zufall(seed: u64, p: Punkt) -> u64 {
    let x = (p.0 * 10.0).round() as i64 as u64;
    let z = (p.1 * 10.0).round() as i64 as u64;
    mischen(seed ^ mischen(x ^ mischen(z)))
}

/// Road segments in grid cells, for "is another road close?".
/// Segments per cell: edge index and the two ends.
type Zellen = std::collections::HashMap<(i64, i64), Vec<(usize, Punkt, Punkt)>>;

struct Raster {
    zellen: Zellen,
}

impl Raster {
    fn neu(netz: &Netz) -> Raster {
        let mut zellen: Zellen = Default::default();
        for (i, k) in netz.kanten.iter().enumerate() {
            for w in k.punkte.windows(2) {
                let rand = k.breite / 2.0 + ANDERE_STRASSE;
                let (lo_x, hi_x) = (w[0].0.min(w[1].0) - rand, w[0].0.max(w[1].0) + rand);
                let (lo_z, hi_z) = (w[0].1.min(w[1].1) - rand, w[0].1.max(w[1].1) + rand);
                for cx in zelle(lo_x)..=zelle(hi_x) {
                    for cz in zelle(lo_z)..=zelle(hi_z) {
                        zellen.entry((cx, cz)).or_default().push((i, w[0], w[1]));
                    }
                }
            }
        }
        Raster { zellen }
    }

    /// Does a road other than `eigene` come closer than its half width plus `rand` to `p`?
    fn fremd_nah(&self, netz: &Netz, p: Punkt, eigene: usize) -> bool {
        let Some(liste) = self.zellen.get(&(zelle(p.0), zelle(p.1))) else {
            return false;
        };
        liste.iter().any(|&(i, a, b)| {
            i != eigene && strecke_abstand(p, a, b) < netz.kanten[i].breite / 2.0 + ANDERE_STRASSE
        })
    }
}

fn zelle(v: f64) -> i64 {
    (v / ZELLE).floor() as i64
}

fn strecke_abstand(p: Punkt, a: Punkt, b: Punkt) -> f64 {
    let d = (b.0 - a.0, b.1 - a.1);
    let len2 = d.0 * d.0 + d.1 * d.1;
    let t = if len2 > 0.0 {
        (((p.0 - a.0) * d.0 + (p.1 - a.1) * d.1) / len2).clamp(0.0, 1.0)
    } else {
        0.0
    };
    abstand(p, (a.0 + d.0 * t, a.1 + d.1 * t))
}

/// Clearance at node `n` from edge `kante`: junctions keep their crossing roads and crosswalks
/// clear, plain ends a little.
fn freiraum(netz: &Netz, n: usize) -> f64 {
    let an = &netz.an[n];
    if an.len() < 3 {
        return ENDE;
    }
    let breit = an
        .iter()
        .map(|&i| netz.kanten[i].breite)
        .fold(0.0, f64::max);
    breit / 2.0 + KREUZUNG
}

fn richtung(punkte: &[Punkt], w: f64, laenge: f64) -> Punkt {
    let q = an_stelle(punkte, (w + 1.0).min(laenge));
    let r = an_stelle(punkte, (w - 1.0).max(0.0));
    let len = abstand(r, q).max(1e-9);
    ((q.0 - r.0) / len, (q.1 - r.1) / len)
}

/// All kerbside spots of `netz` (occupied or not); `frei` are points to keep clear
/// (stations, taxi stands, stops). The same input gives the same spots.
pub fn plaetze(netz: &Netz, frei: &[Punkt], seed: u64) -> Vec<Stellplatz> {
    let raster = Raster::neu(netz);
    let mut out = Vec::new();
    for (i, k) in netz.kanten.iter().enumerate() {
        if !PARK_KLASSEN.contains(&k.klasse) {
            continue;
        }
        let von = freiraum(netz, k.a) + ABSTAND_PLATZ / 2.0;
        let bis = k.laenge - freiraum(netz, k.b) - ABSTAND_PLATZ / 2.0;
        let mut w = von;
        while w <= bis && out.len() < MAX_PLAETZE {
            for seite in [1.0, -1.0] {
                if let Some(p) = platz(netz, &raster, frei, seed, i, w, seite) {
                    out.push(p);
                }
            }
            w += ABSTAND_PLATZ;
        }
    }
    out
}

/// The spot `w` m along edge `i` on the right of driving direction a → b (`seite` 1) or b → a.
fn platz(
    netz: &Netz,
    raster: &Raster,
    frei: &[Punkt],
    seed: u64,
    i: usize,
    w: f64,
    seite: f64,
) -> Option<Stellplatz> {
    let k = &netz.kanten[i];
    let halb = ABSTAND_PLATZ / 2.0;
    let vorn = richtung(&k.punkte, (w + halb).min(k.laenge), k.laenge);
    let hinten = richtung(&k.punkte, (w - halb).max(0.0), k.laenge);
    let knick =
        (vorn.0 * hinten.1 - vorn.1 * hinten.0).atan2(vorn.0 * hinten.0 + vorn.1 * hinten.1);
    if knick.abs() > MAX_KNICK {
        return None;
    }
    let mitte = an_stelle(&k.punkte, w);
    let dir = richtung(&k.punkte, w, k.laenge);
    let dir = (dir.0 * seite, dir.1 * seite);
    let off = k.breite / 2.0 + AM_RAND;
    let p = (mitte.0 - dir.1 * off, mitte.1 + dir.0 * off);
    // The car's ends must stay clear as well (bridges, a road just around the corner).
    let ende = (dir.0 * halb, dir.1 * halb);
    let ecken = [
        p,
        (p.0 + ende.0, p.1 + ende.1),
        (p.0 - ende.0, p.1 - ende.1),
    ];
    if ecken.iter().any(|&e| raster.fremd_nah(netz, e, i)) {
        return None;
    }
    if frei.iter().any(|&f| abstand(f, p) < FREI_UM) {
        return None;
    }
    let h = zufall(seed, p);
    Some(Stellplatz {
        x: (p.0 * 10.0).round() / 10.0,
        z: (p.1 * 10.0).round() / 10.0,
        yaw: yaw_von(dir),
        k: k.klasse,
        r: (h >> 11) as f64 / (1u64 << 53) as f64,
        art: (h & 0xFFFF_FFFF) as u32 ^ (h >> 40) as u32,
    })
}

/// A car standing within this distance (m) of a spot's middle takes it.
const BESETZT_M: f64 = 5.0;

/// The free spot (never occupied by the city, none of `besetzt` stands there) closest to `p`,
/// at most `max` m away.
pub fn freier_bei<'a>(
    plaetze: &'a [Stellplatz],
    p: Punkt,
    max: f64,
    dichte: f64,
    besetzt: &[Punkt],
) -> Option<&'a Stellplatz> {
    plaetze
        .iter()
        .filter(|s| nie_belegt(s, dichte))
        .filter(|s| besetzt.iter().all(|b| abstand(*b, (s.x, s.z)) > BESETZT_M))
        .map(|s| (abstand(p, (s.x, s.z)), s))
        .filter(|(d, _)| *d <= max)
        .min_by(|a, b| a.0.total_cmp(&b.0))
        .map(|(_, s)| s)
}
