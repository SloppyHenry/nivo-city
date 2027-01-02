//! Taxis: stands chosen from the road network (the same for every client and the server), the
//! fare by distance, and the ways a hailed taxi comes to the kerb and drives off again.

use serde::Serialize;

use super::netz::SCHNELL_KLASSEN;
use super::netz::{Netz, Punkt, abstand, an_stelle, stueck};
use super::route::route;
use super::saeulen::Saeule;
use super::taxi_weg::{Weg, weg};

/// Shortest edge that gets a stand (room for the row of taxis), in m.
const MIN_KANTE: f64 = 70.0;
/// One stand per this much road, at least [`MIN_ANZAHL`], at most [`MAX_ANZAHL`].
const STRASSE_JE_STAND: f64 = 1800.0;
const MIN_ANZAHL: usize = 3;
const MAX_ANZAHL: usize = 12;
/// Taxis waiting in a row per stand and their spacing along the road in m.
pub const PLAETZE: usize = 3;
const ABSTAND_PLATZ: f64 = 6.5;
/// The taxis stand this far beyond the roadway edge, like parked cars; the sign further out.
const AM_RAND: f64 = super::parken::AM_RAND;
const SCHILD_RAND: f64 = 2.2;

/// Default tariff: base fare and one more CR for every started [`METER_JE_CR`] metres (the
/// server admin can change both).
pub const GRUNDPREIS: i64 = 5;
pub const METER_JE_CR: i64 = 250;

/// One can hail a taxi up to this far beyond the roadway edge, in m.
pub const RUF_RAND: f64 = 8.0;
/// A hailed taxi comes from about this far away (straight line), at least [`MIN_ANFAHRT`].
const ANFAHRT: f64 = 160.0;
const MIN_ANFAHRT: f64 = 70.0;
/// A hailed taxi stops this far before the spot beside the player, in m.
const VOR_DIR: f64 = 7.0;
/// So many start nodes are tried for the approach.
const VERSUCHE: usize = 8;

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Platz {
    pub x: f64,
    pub z: f64,
    /// Facing along the road (Godot car yaw: 0 drives towards +z).
    pub yaw: f64,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Stand {
    pub id: String,
    pub name: String,
    /// The sign beside the first taxi.
    pub x: f64,
    pub z: f64,
    pub yaw: f64,
    pub plaetze: Vec<Platz>,
}

const NAMEN: [&str; 12] = [
    "Markt", "Bahnhof", "Hafen", "Park", "Turm", "Brücke", "Allee", "Zentrum", "Ufer", "Tor",
    "Hügel", "Kreuz",
];

/// Metres a player may move in taxi mode for a paid ride of `meter`: the way itself plus room
/// for lane changes, the walk into the taxi and the stop at the kerb.
pub fn freistrecke(meter: i64) -> f64 {
    meter.max(0) as f64 * 1.25 + 60.0
}

/// Fare in CR for a ride of `meter` at base fare `grund` and one CR per started `je_cr` m.
pub fn fahrpreis(meter: i64, grund: i64, je_cr: i64) -> i64 {
    let je = je_cr.max(1);
    grund.max(0) + (meter.max(0) + je - 1) / je
}

fn gerundet(v: f64) -> f64 {
    (v * 10.0).round() / 10.0
}

/// Godot yaw of a direction in the xz plane.
pub fn yaw_von(dir: Punkt) -> f64 {
    dir.0.atan2(dir.1)
}

/// The stands of `netz`, spread over the city and away from the charging stations.
pub fn staende(netz: &Netz, saeulen: &[Saeule]) -> Vec<Stand> {
    let kandidaten: Vec<usize> = (0..netz.kanten.len())
        .filter(|&i| {
            let k = &netz.kanten[i];
            k.laenge >= MIN_KANTE && !SCHNELL_KLASSEN.contains(&k.klasse)
        })
        .collect();
    if kandidaten.is_empty() {
        return Vec::new();
    }
    let mitte = |i: usize| {
        let k = &netz.kanten[i];
        an_stelle(&k.punkte, k.laenge / 2.0)
    };
    let strasse: f64 = netz.kanten.iter().map(|k| k.laenge).sum();
    let anzahl = ((strasse / STRASSE_JE_STAND) as usize)
        .clamp(MIN_ANZAHL, MAX_ANZAHL)
        .min(kandidaten.len());
    // Farthest point first, seeded with the stations so taxis and charging stay apart.
    let mut naechst: Vec<f64> = kandidaten
        .iter()
        .map(|&i| {
            let m = mitte(i);
            saeulen
                .iter()
                .map(|s| abstand(m, (s.x, s.z)))
                .fold(f64::INFINITY, f64::min)
        })
        .collect();
    let mut gewaehlt: Vec<usize> = Vec::new();
    while gewaehlt.len() < anzahl {
        let Some(neu) = (0..kandidaten.len())
            .filter(|i| !gewaehlt.contains(i))
            .max_by(|&a, &b| naechst[a].total_cmp(&naechst[b]).then(b.cmp(&a)))
        else {
            break;
        };
        gewaehlt.push(neu);
        let m = mitte(kandidaten[neu]);
        for (i, &k) in kandidaten.iter().enumerate() {
            naechst[i] = naechst[i].min(abstand(mitte(k), m));
        }
    }
    gewaehlt
        .iter()
        .enumerate()
        .map(|(n, &i)| stand(netz, kandidaten[i], n))
        .collect()
}

fn stand(netz: &Netz, kante: usize, n: usize) -> Stand {
    let k = &netz.kanten[kante];
    stand_bei(netz, kante, k.laenge / 2.0, 1.0, n)
}

/// A stand on edge `kante` around `mitte` m from its start, on the right of the driving
/// direction a → b (`richtung` 1) or b → a (−1).
pub fn stand_bei(netz: &Netz, kante: usize, mitte: f64, richtung: f64, n: usize) -> Stand {
    let k = &netz.kanten[kante];
    let seite = |weg: f64, rand: f64| {
        let w = weg.clamp(0.0, k.laenge);
        let p = an_stelle(&k.punkte, w);
        let q = an_stelle(&k.punkte, (w + 1.0).min(k.laenge));
        let r = an_stelle(&k.punkte, (w - 1.0).max(0.0));
        let len = abstand(r, q).max(1e-9);
        let dir = (richtung * (q.0 - r.0) / len, richtung * (q.1 - r.1) / len);
        // Right-hand side of the driving direction.
        let off = k.breite / 2.0 + rand;
        ((p.0 - dir.1 * off, p.1 + dir.0 * off), dir)
    };
    let plaetze = (0..PLAETZE)
        .map(|i| {
            let weg = mitte + richtung * (ABSTAND_PLATZ - i as f64 * ABSTAND_PLATZ);
            let (p, dir) = seite(weg, AM_RAND);
            Platz {
                x: gerundet(p.0),
                z: gerundet(p.1),
                yaw: yaw_von(dir),
            }
        })
        .collect();
    let (schild, dir) = seite(mitte + richtung * ABSTAND_PLATZ * 1.6, SCHILD_RAND);
    Stand {
        id: format!("t{}", n + 1),
        name: format!("Taxistand {}", NAMEN[n % NAMEN.len()]),
        x: gerundet(schild.0),
        z: gerundet(schild.1),
        // The sign faces the road.
        yaw: yaw_von((dir.1, -dir.0)),
        plaetze,
    }
}

/// Is `p` close enough to a road to hail a taxi there?
pub fn am_strassenrand(netz: &Netz, p: Punkt) -> bool {
    netz.lage(p)
        .is_some_and(|l| l.abstand <= netz.kanten[l.kante].breite / 2.0 + RUF_RAND)
}

/// The way of a hailed taxi to the road beside `p`: from a node about [`ANFAHRT`] away, coming
/// along the road so that `p` is on its right and it stops at the player's kerb.
pub fn anfahrt(netz: &Netz, p: Punkt) -> Option<Weg> {
    if !am_strassenrand(netz, p) {
        return None;
    }
    let ziel = netz.lage(p)?.fuss;
    let mut ersatz = None;
    for k in knoten_um(netz, ziel, None) {
        let Some(mut r) = route(netz, netz.knoten[k], ziel) else {
            continue;
        };
        // Stops a little before the player, so they see it pull up.
        let pts: Vec<Punkt> = r.punkte.iter().map(|q| (q[0], q[1])).collect();
        let lang = super::netz::laenge(&pts);
        if lang > VOR_DIR * 2.0 {
            r.punkte = stueck(&pts, 0.0, lang - VOR_DIR)
                .iter()
                .map(|q| [q.0, q.1])
                .collect();
        }
        let w = weg(netz, &r, true);
        if rechts_davon(&w.punkte, p) {
            return Some(w);
        }
        ersatz.get_or_insert(w);
    }
    ersatz
}

/// Is `p` on the right of the last stretch of `punkte`?
fn rechts_davon(punkte: &[[f64; 2]], p: Punkt) -> bool {
    let [.., a, b] = punkte else {
        return true;
    };
    // Right of (dx, dz) is (−dz, dx), as in `taxi_fahrt::spurlinie`.
    let (dx, dz) = (b[0] - a[0], b[1] - a[1]);
    (p.0 - b[0]) * -dz + (p.1 - b[1]) * dx > 0.0
}

/// The paid ride from `von` to `nach`, ending at the kerb.
pub fn fahrt(netz: &Netz, von: Punkt, nach: Punkt) -> Option<Weg> {
    route(netz, von, nach).map(|r| weg(netz, &r, true))
}

/// The way of a taxi driving off from `p`, preferring nodes ahead of `yaw`.
pub fn abfahrt(netz: &Netz, p: Punkt, yaw: f64) -> Option<Weg> {
    let start = netz.lage(p)?.fuss;
    for k in knoten_um(netz, start, Some((yaw.sin(), yaw.cos()))) {
        if let Some(r) = route(netz, start, netz.knoten[k]) {
            return Some(weg(netz, &r, false));
        }
    }
    None
}

/// Nodes at least [`MIN_ANFAHRT`] from `p`, the ones closest to [`ANFAHRT`] first; with
/// `vorn` those ahead of that direction before the others.
fn knoten_um(netz: &Netz, p: Punkt, vorn: Option<Punkt>) -> Vec<usize> {
    let mut liste: Vec<(bool, f64, usize)> = netz
        .knoten
        .iter()
        .enumerate()
        .filter(|(i, k)| abstand(**k, p) >= MIN_ANFAHRT && !netz.an[*i].is_empty())
        .map(|(i, k)| {
            let hinten = vorn.is_some_and(|d| (k.0 - p.0) * d.0 + (k.1 - p.1) * d.1 < 0.0);
            (hinten, (abstand(*k, p) - ANFAHRT).abs(), i)
        })
        .collect();
    liste.sort_by(|a, b| a.0.cmp(&b.0).then(a.1.total_cmp(&b.1)).then(a.2.cmp(&b.2)));
    liste.into_iter().take(VERSUCHE).map(|t| t.2).collect()
}

#[cfg(test)]
mod tests {
    use super::super::netz::tests::gitter;
    use super::super::saeulen::saeulen;
    use super::*;

    #[test]
    fn allowance_covers_the_ride() {
        assert_eq!(super::freistrecke(400), 560.0);
        assert_eq!(super::freistrecke(-5), 60.0);
    }

    #[test]
    fn fare_grows_per_started_step() {
        let p = |m| fahrpreis(m, GRUNDPREIS, METER_JE_CR);
        assert_eq!(p(0), GRUNDPREIS);
        assert_eq!(p(1), GRUNDPREIS + 1);
        assert_eq!(p(250), GRUNDPREIS + 1);
        assert_eq!(p(251), GRUNDPREIS + 2);
        assert_eq!(p(-40), GRUNDPREIS);
        assert_eq!(fahrpreis(1000, 0, 0), 1000, "a zero step counts as 1 m");
    }

    #[test]
    fn stands_line_up_beside_the_road_away_from_stations() {
        let netz = gitter();
        let s = saeulen(&netz);
        let t = staende(&netz, &s);
        assert!(t.len() >= MIN_ANZAHL, "{}", t.len());
        assert_eq!(t, staende(&netz, &s), "the same every time");
        for a in &t {
            assert_eq!(a.plaetze.len(), PLAETZE);
            for p in &a.plaetze {
                let l = netz.lage((p.x, p.z)).unwrap();
                let rand = netz.kanten[l.kante].breite / 2.0 + AM_RAND;
                assert!((l.abstand - rand).abs() < 0.2, "{} vs {rand}", l.abstand);
            }
            let (p, q) = (&a.plaetze[0], &a.plaetze[1]);
            let gap = abstand((p.x, p.z), (q.x, q.z));
            assert!((gap - ABSTAND_PLATZ).abs() < 0.3, "{gap}");
            for b in &t {
                assert!(a.id == b.id || abstand((a.x, a.z), (b.x, b.z)) > 30.0);
            }
        }
    }

    #[test]
    fn hailed_taxi_comes_to_the_kerb() {
        let netz = gitter();
        let k = &netz.kanten[0];
        let mitte = an_stelle(&k.punkte, k.laenge / 2.0);
        // Edge 0 runs along x; the player stands beside it.
        let neben = (mitte.0, mitte.1 + k.breite / 2.0 + 2.0);
        let r = anfahrt(&netz, neben).expect("a way");
        let ende = *r.punkte.last().unwrap();
        let d = abstand((ende[0], ende[1]), mitte);
        assert!(
            (d - VOR_DIR).abs() < 0.5,
            "stops before the player: {ende:?} {d}"
        );
        assert!(
            rechts_davon(&r.punkte, neben),
            "comes along the player's side"
        );
        let drueben = (mitte.0, mitte.1 - k.breite / 2.0 - 2.0);
        let r2 = anfahrt(&netz, drueben).expect("a way");
        assert!(
            rechts_davon(&r2.punkte, drueben),
            "and on the other side the other way"
        );
        let ab = abfahrt(&netz, mitte, 0.0).expect("a way off");
        assert!(ab.meter > 30, "{}", ab.meter);
    }

    #[test]
    fn no_taxi_far_from_any_road() {
        let netz = gitter();
        assert!(anfahrt(&netz, (5000.0, 5000.0)).is_none());
        assert!(!am_strassenrand(&netz, (5000.0, 5000.0)));
    }
}
