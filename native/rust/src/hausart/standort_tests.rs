use std::collections::BTreeMap;

use serde_json::Value;

use super::Wunsch;
use super::lage::{Rund, Wasser};
use super::standort::*;
use super::tests::{karten, lesen, projekt};

const HAUS: &str = "altstadt/haus_erker";

fn wand(mitte: [f32; 2], hinaus: [f32; 2]) -> Wand {
    Wand { mitte, hinaus }
}

/// A house of 8 x 13 m whose door looks north (-z).
fn haus(x: f32, z: f32) -> (Wand, [Wand; 2], Wand) {
    let vorn = wand([x, z - 6.5], [0.0, -1.0]);
    let links = wand([x - 4.0, z], [-1.0, 0.0]);
    let hinten = wand([x, z + 6.5], [0.0, 1.0]);
    (vorn, [links, wand([x + 4.0, z], [1.0, 0.0])], hinten)
}

fn strassen(liste: &[(Klasse, [[f32; 2]; 2])]) -> Strassen {
    let mut s = Strassen::default();
    for (k, l) in liste {
        s.dazu(*k, "", l);
    }
    s
}

const VORN: [[f32; 2]; 2] = [[-100.0, -14.0], [100.0, -14.0]];
const RECHTS: [[f32; 2]; 2] = [[12.0, -14.0], [12.0, 100.0]];

fn ist_laden(liste: &[(Klasse, [[f32; 2]; 2])]) -> bool {
    steht_im_laden(&strassen(liste))
}

fn steht_im_laden(s: &Strassen) -> bool {
    let (vorn, seiten, hinten) = haus(0.0, 0.0);
    s.laden(vorn, seiten, hinten)
}

#[test]
fn large_streets_have_shops_and_quiet_ones_homes() {
    for k in [Klasse::Main, Klasse::Boulevard, Klasse::Collector] {
        assert!(ist_laden(&[(k, VORN)]), "{k:?}");
    }
    for k in [Klasse::Grid, Klasse::Residential, Klasse::Lane] {
        assert!(!ist_laden(&[(k, VORN)]), "{k:?}");
    }
    assert!(!ist_laden(&[]), "without any street");
}

#[test]
fn corners_have_shops() {
    assert!(ist_laden(&[
        (Klasse::Grid, VORN),
        (Klasse::Residential, RECHTS)
    ]));
    assert!(ist_laden(&[
        (Klasse::Residential, VORN),
        (Klasse::Main, RECHTS)
    ]));
    assert!(!ist_laden(&[
        (Klasse::Residential, VORN),
        (Klasse::Lane, RECHTS)
    ]));
}

#[test]
fn squares_have_shops() {
    let an = |name: &str| {
        let mut s = Strassen::default();
        s.dazu(Klasse::Lane, name, &VORN);
        steht_im_laden(&s)
    };
    for name in ["Lindenplatz", "Alter Markt", "Union Square"] {
        assert!(an(name), "{name}");
    }
    for name in ["", "Marktstraße", "Wendeplatz", "Am Sportplatz"] {
        assert!(!an(name), "{name}");
    }
    let rund = |z: f32| {
        let mut s = strassen(&[(Klasse::Lane, VORN)]);
        s.plaetze.push(Rund {
            mitte: [0.0, z],
            radius: 18.0,
        });
        steht_im_laden(&s)
    };
    assert!(rund(-40.0), "in front");
    assert!(!rund(40.0), "behind the house");
    assert!(!rund(-80.0), "too far away");
}

/// Water in all rows of 8 m from `z` on (`z` < 0: up to it).
fn see(z: f32) -> Wasser {
    let nass = |r: i32| {
        let m = -200.0 + 8.0 * r as f32;
        if z < 0.0 { m <= z } else { m >= z }
    };
    let zellen: Vec<u8> = (0..50 * 50).map(|i| nass(i / 50).into()).collect();
    Wasser::neu(&zellen, 50, [-200.0, -200.0], 8.0)
}

#[test]
fn the_first_row_at_the_water_has_shops() {
    let am = |wasser: Wasser, liste: &[(Klasse, [[f32; 2]; 2])]| {
        let mut s = strassen(liste);
        s.wasser = wasser;
        steht_im_laden(&s)
    };
    let vorn = (Klasse::Lane, VORN);
    assert!(am(see(90.0), &[vorn]), "behind the house");
    assert!(!am(see(150.0), &[vorn]), "far behind the house");
    assert!(am(see(-40.0), &[vorn]), "over the quay street");
    assert!(!am(see(-90.0), &[vorn]), "second row");
    let hinten = (Klasse::Lane, [[-100.0, 40.0], [100.0, 40.0]]);
    assert!(!am(see(90.0), &[vorn, hinten]), "a street in between");
}

#[test]
fn a_river_counts_and_a_brook_does_not() {
    let an = |breit: f32| {
        let mut s = strassen(&[(Klasse::Lane, VORN)]);
        s.wasser = Wasser::neu(&[0; 2500], 50, [-200.0, -200.0], 8.0);
        s.wasser
            .fluss(&[[-190.0, 60.0, breit], [190.0, 60.0, breit]]);
        steht_im_laden(&s)
    };
    assert!(an(40.0));
    assert!(!an(6.0));
}

#[test]
fn a_street_behind_the_house_does_not_count() {
    let hinten = [[-100.0, 14.0], [100.0, 14.0]];
    assert!(!ist_laden(&[
        (Klasse::Residential, VORN),
        (Klasse::Main, hinten)
    ]));
}

#[test]
fn what_the_map_says_goes_first() {
    let mit = |art: &str| Wunsch {
        art: Some(art.into()),
        ..Wunsch::default()
    };
    let wohnen = format!("{HAUS}{ZUSATZ}");
    assert_eq!(fassung(HAUS, &mit(LADEN), || false), HAUS);
    assert_eq!(fassung(HAUS, &mit(WOHNHAUS), || true), wohnen);
    assert_eq!(fassung(HAUS, &Wunsch::default(), || true), HAUS);
    assert_eq!(fassung(HAUS, &Wunsch::default(), || false), wohnen);
    assert_eq!(fassung(&wohnen, &Wunsch::default(), || true), HAUS);
}

#[test]
fn models_without_a_home_version_stay_as_they_are() {
    for m in ["nachtleben/techno_club", "altstadt/haus_schmal", "no/model"] {
        assert_eq!(fassung(m, &Wunsch::default(), || false), m);
        assert_eq!(stamm(m), m);
    }
}

fn zahl(v: &Value) -> f32 {
    v.as_f64().expect("number") as f32
}

/// Ids are written as `1` or `1.0`.
fn nummer(v: &Value) -> i64 {
    v.as_f64().expect("id") as i64
}

fn strassen_von(karte: &Value) -> Strassen {
    let klassen = [
        "MAIN",
        "BOULEVARD",
        "COLLECTOR",
        "GRID",
        "RESIDENTIAL",
        "LANE",
    ];
    let knoten: BTreeMap<i64, [f32; 2]> = (karte["knoten"].as_array().unwrap().iter())
        .map(|k| (nummer(&k["id"]), [zahl(&k["x"]), zahl(&k["z"])]))
        .collect();
    let mut out = Strassen::default();
    for s in karte["segmente"].as_array().unwrap() {
        let name = s["class"].as_str().unwrap_or("");
        let name = if name == "PEDESTRIAN" { "GRID" } else { name };
        let Some(k) = (klassen.iter().position(|c| *c == name)).and_then(|i| Klasse::aus(i as i32))
        else {
            continue;
        };
        let mut linie = vec![knoten[&nummer(&s["a"])]];
        linie.extend(
            (s["points"].as_array().into_iter().flatten()).map(|p| [zahl(&p[0]), zahl(&p[1])]),
        );
        linie.push(knoten[&nummer(&s["b"])]);
        out.dazu(k, s["name"].as_str().unwrap_or(""), &linie);
    }
    out
}

/// Every map stays loadable: each house keeps its place and model or gets the home version of
/// it, and asking twice gives the same.
#[test]
fn every_map_gives_each_house_one_version() {
    let meta = lesen(&projekt("resources/world/building_meta.json"));
    let mut summe = [0, 0];
    for pfad in karten() {
        let karte = lesen(&pfad);
        let strassen = strassen_von(&karte);
        for h in karte["gebaeude"]["gesetzt"]
            .as_array()
            .into_iter()
            .flatten()
        {
            let modell = h["key"].as_str().unwrap();
            let wunsch: Wunsch = serde_json::from_value(h["laden"].clone()).unwrap_or_default();
            let kasten = &meta["models"][stamm(modell)]["aabb"];
            if !hat_wohnfassung(modell) || kasten.is_null() {
                assert_eq!(fassung(modell, &wunsch, || false), stamm(modell));
                continue;
            }
            let (x, z) = (zahl(&h["x"]), zahl(&h["z"]));
            let (s, c) = zahl(&h["rot"]).to_radians().sin_cos();
            let (links, vorn, breit) = (zahl(&kasten[0]), zahl(&kasten[2]), zahl(&kasten[3]));
            let tief = zahl(&kasten[5]);
            let ort = |lx: f32, lz: f32| [x + lx * c + lz * s, z - lx * s + lz * c];
            let laden = || {
                strassen.laden(
                    wand(ort(0.0, vorn), [-s, -c]),
                    [
                        wand(ort(links, 0.0), [-c, s]),
                        wand(ort(links + breit, 0.0), [c, -s]),
                    ],
                    wand(ort(0.0, vorn + tief), [s, c]),
                )
            };
            let neu = fassung(modell, &wunsch, laden);
            assert_eq!(neu, fassung(modell, &wunsch, laden), "{pfad:?}");
            assert_eq!(stamm(&neu), stamm(modell), "{pfad:?}");
            summe[usize::from(neu.ends_with(ZUSATZ))] += 1;
        }
    }
    println!("shops {}, homes {}", summe[0], summe[1]);
}
