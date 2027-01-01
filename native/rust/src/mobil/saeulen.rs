//! Charging stations: chosen from the road network so that every client finds the same ones,
//! spread over the city (farthest point first), at the roadside of an edge's middle.

use serde::Serialize;

use super::netz::SCHNELL_KLASSEN;
use super::netz::{Netz, Punkt, abstand, an_stelle};

/// Shortest edge that gets a station, in m.
const MIN_KANTE: f64 = 40.0;
/// One station per this much road, at least [`MIN_ANZAHL`], at most [`MAX_ANZAHL`].
const STRASSE_JE_SAEULE: f64 = 1500.0;
const MIN_ANZAHL: usize = 4;
const MAX_ANZAHL: usize = 48;
/// Distance from the road edge in m.
const RAND: f64 = 2.5;

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Saeule {
    pub id: String,
    pub name: String,
    pub x: f64,
    pub z: f64,
    /// Facing towards the road, radians around y (Godot: 0 looks along −z).
    pub yaw: f64,
    /// Stands in the map already ([`super::saeulen_gesetzt`]): nothing to put up for it.
    pub gesetzt: bool,
}

const NAMEN: [&str; 16] = [
    "Volt", "Ampere", "Funke", "Blitz", "Strom", "Pol", "Kabel", "Spule", "Ohm", "Watt", "Joule",
    "Tesla", "Faraday", "Kelvin", "Neon", "Plasma",
];

/// Name of station number `i`: each one only once, "Volt" and later "Volt 2".
fn name(i: usize) -> String {
    let wort = NAMEN[i % NAMEN.len()];
    match i / NAMEN.len() {
        0 => format!("Ladepunkt {wort}"),
        n => format!("Ladepunkt {wort} {}", n + 1),
    }
}

/// The stations of `netz`, always the same ones for the same network.
pub fn saeulen(netz: &Netz) -> Vec<Saeule> {
    let kandidaten: Vec<(Punkt, Punkt, f64)> = netz
        .kanten
        .iter()
        .filter(|k| k.laenge >= MIN_KANTE && !SCHNELL_KLASSEN.contains(&k.klasse))
        .map(|k| {
            let mitte = an_stelle(&k.punkte, k.laenge / 2.0);
            let vor = an_stelle(&k.punkte, k.laenge / 2.0 + 1.0);
            let dir = (vor.0 - mitte.0, vor.1 - mitte.1);
            let len = dir.0.hypot(dir.1).max(1e-9);
            // Right-hand side of the driving direction a -> b.
            let rechts = (-dir.1 / len, dir.0 / len);
            let off = k.breite / 2.0 + RAND;
            (
                mitte,
                (mitte.0 + rechts.0 * off, mitte.1 + rechts.1 * off),
                0.0,
            )
        })
        .collect();
    if kandidaten.is_empty() {
        return Vec::new();
    }
    let strasse: f64 = netz.kanten.iter().map(|k| k.laenge).sum();
    let anzahl = ((strasse / STRASSE_JE_SAEULE) as usize)
        .clamp(MIN_ANZAHL, MAX_ANZAHL)
        .min(kandidaten.len());
    let n = netz.knoten.len().max(1) as f64;
    let schwer = netz
        .knoten
        .iter()
        .fold((0.0, 0.0), |s, p| (s.0 + p.0 / n, s.1 + p.1 / n));
    let mut gewaehlt: Vec<usize> = Vec::new();
    let mut naechst: Vec<f64> = kandidaten.iter().map(|_| f64::INFINITY).collect();
    let erster = (0..kandidaten.len())
        .min_by(|&a, &b| {
            abstand(kandidaten[a].0, schwer).total_cmp(&abstand(kandidaten[b].0, schwer))
        })
        .unwrap_or(0);
    gewaehlt.push(erster);
    while gewaehlt.len() < anzahl {
        let letzt = kandidaten[*gewaehlt.last().unwrap_or(&0)].0;
        for (i, k) in kandidaten.iter().enumerate() {
            naechst[i] = naechst[i].min(abstand(k.0, letzt));
        }
        let Some(neu) = (0..kandidaten.len())
            .filter(|i| !gewaehlt.contains(i))
            .max_by(|&a, &b| naechst[a].total_cmp(&naechst[b]).then(b.cmp(&a)))
        else {
            break;
        };
        gewaehlt.push(neu);
    }
    gewaehlt
        .iter()
        .enumerate()
        .map(|(i, &k)| {
            let (strasse, ort, _) = kandidaten[k];
            Saeule {
                id: format!("s{}", i + 1),
                name: name(i),
                x: (ort.0 * 10.0).round() / 10.0,
                z: (ort.1 * 10.0).round() / 10.0,
                yaw: (-(strasse.0 - ort.0)).atan2(-(strasse.1 - ort.1)),
                gesetzt: false,
            }
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::super::netz::tests::gitter;
    use super::*;

    #[test]
    fn spreads_stations_beside_the_road() {
        let netz = gitter();
        let s = saeulen(&netz);
        assert_eq!(s.len(), 4);
        assert_eq!(s, saeulen(&netz), "the same every time");
        for a in &s {
            let l = netz.lage((a.x, a.z)).unwrap();
            assert!((l.abstand - 6.5).abs() < 0.1, "{}", l.abstand);
            for b in &s {
                assert!(a.id == b.id || abstand((a.x, a.z), (b.x, b.z)) > 60.0);
            }
        }
    }

    #[test]
    fn every_name_only_once() {
        let mut namen: Vec<String> = (0..MAX_ANZAHL).map(name).collect();
        assert_eq!(namen[16], "Ladepunkt Volt 2");
        namen.sort();
        namen.dedup();
        assert_eq!(namen.len(), MAX_ANZAHL);
    }

    #[test]
    fn none_without_roads() {
        assert!(saeulen(&Netz::default()).is_empty());
    }
}
