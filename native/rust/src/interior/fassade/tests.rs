//! A test house of 6 x 6 m with one storey and a window in the front wall (-z).

use std::collections::BTreeMap;

use serde_json::{Map, Value, json};

use super::einheiten::{self, Art};
use super::fenster::{self, Fenster, Status};
use super::haus::{AUSSEN, Haus, INNEN, MOEBEL};
use super::{V3, form, liste, tabelle};
use crate::interior::ausblick::{HINTEN, LINKS};

type Wand = ([V3; 3], u8);

struct Bau {
    fest: Vec<Wand>,
    glas: Vec<[V3; 3]>,
    extras: Map<String, Value>,
}

/// The twelve triangles of a box, corners counter-clockwise from outside.
fn kasten(lo: V3, hi: V3) -> Vec<[V3; 3]> {
    let e = |i: usize| [0, 1, 2].map(|k| if i >> k & 1 == 1 { hi[k] } else { lo[k] });
    [
        [0, 4, 6, 2],
        [1, 3, 7, 5],
        [0, 1, 5, 4],
        [2, 6, 7, 3],
        [0, 2, 3, 1],
        [4, 5, 7, 6],
    ]
    .iter()
    .flat_map(|[a, b, c, d]| [[e(*a), e(*b), e(*c)], [e(*a), e(*c), e(*d)]])
    .collect()
}

impl Bau {
    fn leer(etage: i64) -> Bau {
        let raum = |e: i64, boden: f64| {
            json!({"etage": e, "typ": "wohnen", "einheit": "vorn0", "boden_z": boden,
                "x": [-2.75, 2.75], "y": [-2.75, 2.75]})
        };
        let mut raeume = vec![raum(etage, 0.25)];
        if etage > 0 {
            raeume.push(raum(0, -2.75));
        }
        let extras = json!({"raeume": Value::from(raeume).to_string()});
        Bau {
            fest: Vec::new(),
            glas: Vec::new(),
            extras: extras.as_object().unwrap().clone(),
        }
    }

    /// Walls 0.25 m thick, front with an opening 1.5 x 1.25 m and a pane in it.
    fn neu(etage: i64) -> Bau {
        let mut b = Bau::leer(etage);
        for (lo, hi) in [
            ([-3.0, 0.0, 2.75], [3.0, 3.0, 3.0]),
            ([-3.0, 0.0, -3.0], [-2.75, 3.0, 3.0]),
            ([2.75, 0.0, -3.0], [3.0, 3.0, 3.0]),
            ([-3.0, 3.0, -3.0], [3.0, 3.25, 3.0]),
            ([-3.0, 0.0, -3.0], [3.0, 0.25, 3.0]),
            ([-3.0, 0.0, -3.0], [-0.75, 3.0, -2.75]),
            ([0.75, 0.0, -3.0], [3.0, 3.0, -2.75]),
            ([-0.75, 0.0, -3.0], [0.75, 1.25, -2.75]),
            ([-0.75, 2.5, -3.0], [0.75, 3.0, -2.75]),
        ] {
            b = b.mit(AUSSEN, lo, hi);
        }
        b.glas = kasten([-0.75, 1.25, -3.0], [0.75, 2.5, -2.75]);
        b
    }

    fn mit(mut self, teil: u8, lo: V3, hi: V3) -> Bau {
        self.fest
            .extend(kasten(lo, hi).into_iter().map(|d| (d, teil)));
        self
    }

    /// Bars in the opening between the depths `vorn` and `hinten`.
    fn kreuz(self, vorn: f64, hinten: f64) -> Bau {
        self.mit(AUSSEN, [-0.0625, 1.25, vorn], [0.0625, 2.5, hinten])
            .mit(AUSSEN, [-0.75, 1.8125, vorn], [0.75, 1.9375, hinten])
    }

    fn gedreht(mut self, winkel: f64) -> Bau {
        let (s, c) = winkel.sin_cos();
        let drehen = |p: V3| [p[0] * c + p[2] * s, p[1], p[2] * c - p[0] * s];
        for d in &mut self.fest {
            d.0 = d.0.map(drehen);
        }
        for d in &mut self.glas {
            *d = d.map(drehen);
        }
        self
    }

    fn haus(self) -> Haus {
        Haus::neu(self.extras, &self.fest, &self.glas)
    }

    fn fenster(self) -> Vec<Fenster> {
        fenster::alle(&self.haus())
    }

    fn design(self) -> Vec<&'static str> {
        let h = self.haus();
        let w = &fenster::alle(&h)[0];
        form::vergleich(&h, w, &form::von_aussen(&h, w))
    }
}

#[test]
fn an_open_window_with_a_room_is_fine() {
    let w = Bau::neu(0).fenster();
    assert_eq!(w.len(), 1);
    assert_eq!(w[0].status, Status::Ok);
    assert!((w[0].hi[0] - w[0].lo[0] - 1.5).abs() < 0.01);
    assert!((w[0].lo[1] - 1.25).abs() < 0.01);
    let schraeg = Bau::neu(0).gedreht(0.4).fenster();
    assert_eq!(schraeg.len(), 1);
    assert!((schraeg[0].hi[0] - schraeg[0].lo[0] - 1.5).abs() < 0.14);
}

#[test]
fn walls_and_furniture_behind_the_pane_are_found() {
    let wand = ([-3.0, 0.25, -2.6], [3.0, 3.0, -2.4]);
    let zu = Bau::neu(0).mit(INNEN, wand.0, wand.1).fenster();
    assert_eq!((zu[0].status, zu[0].grund), (Status::Zu, INNEN));
    let teils = Bau::neu(0)
        .mit(MOEBEL, [-3.0, 0.25, -2.7], [0.0, 3.0, -2.4])
        .fenster();
    assert_eq!((teils[0].status, teils[0].grund), (Status::Teils, MOEBEL));
    let mut blind = Bau::neu(0).mit(INNEN, wand.0, wand.1);
    blind.extras["raeume"] = blind.extras["raeume"].clone();
    blind
        .extras
        .insert("blind_json".into(), json!("[[0.1, 3.0, 2.0]]"));
    assert_eq!(blind.fenster()[0].status, Status::Blind);
}

#[test]
fn a_pane_closed_from_outside_and_a_missing_room_are_found() {
    let w = Bau::neu(0)
        .mit(AUSSEN, [-3.0, 0.0, -3.3], [3.0, 3.0, -3.1])
        .fenster();
    assert_eq!(w.len(), 1);
    assert_eq!(w[0].status, Status::NurInnen);
    let mut ohne = Bau::neu(0);
    ohne.extras.clear();
    let h = ohne.haus();
    let (w, zahlen) = liste::messen(&h);
    assert_eq!(w[0].status, Status::OhneRaum);
    assert!(
        zahlen.is_empty(),
        "no rooms at all: an empty shell, not a defect"
    );
}

#[test]
fn a_pane_of_its_own_on_the_room_side_is_no_second_window() {
    let balken = ([-0.75, 1.8125, -3.1], [0.75, 1.9375, -3.0]);
    let mut b = Bau::neu(0).mit(AUSSEN, balken.0, balken.1);
    b.glas = kasten([-0.75, 1.25, -3.0], [0.75, 2.5, -2.99]);
    b.glas
        .extend(kasten([-0.75, 1.25, -2.76], [0.75, 2.5, -2.75]));
    let w = b.fenster();
    assert_eq!(w.len(), 1);
    assert_eq!(w[0].status, Status::Ok);
}

#[test]
fn a_hall_over_two_storeys_has_windows_upstairs() {
    let mut b = Bau::neu(0);
    let raum = |e: i64, boden: f64, x: [f64; 2], hoehe: f64| {
        json!({"etage": e, "typ": "halle", "boden_z": boden, "hoehe_m": hoehe,
            "x": x, "y": [-2.75, 2.75]})
    };
    // The upper storey starts below the pane and has a room only next to it.
    let raeume = |hoch: f64| {
        let oben = raum(1, 1.0, [2.0, 2.75], 2.0);
        Value::from(vec![raum(0, 0.25, [-2.75, 1.5], hoch), oben]).to_string()
    };
    b.extras.insert("raeume".into(), json!(raeume(2.75)));
    assert_eq!(b.fenster()[0].status, Status::Ok);
    let mut b = Bau::neu(0).mit(INNEN, [-2.75, 1.0, -2.75], [2.75, 1.1, 2.75]);
    b.extras.insert("raeume".into(), json!(raeume(0.75)));
    assert_eq!(b.fenster()[0].status, Status::OhneRaum);
}

#[test]
fn a_narrow_jamb_is_no_window() {
    let mut b = Bau::neu(0);
    b.glas.extend(kasten([1.5, 1.0, -3.1], [1.75, 2.5, -3.0]));
    assert_eq!(b.fenster().len(), 1);
}

#[test]
fn bars_count_from_both_sides() {
    assert!(Bau::neu(0).design().is_empty());
    let aussen = Bau::neu(0).kreuz(-3.1, -3.0).haus();
    let w = &fenster::alle(&aussen)[0];
    assert_eq!(form::von_aussen(&aussen, w).sprossen, [1, 1]);
    assert_eq!(form::von_innen(&aussen, w).sprossen, [1, 1]);
    assert_eq!(Bau::neu(0).kreuz(-2.75, -2.65).design(), ["sprossen"]);
    let schmal = Bau::neu(0).mit(INNEN, [-0.75, 1.25, -2.7], [-0.35, 2.5, -2.6]);
    assert_eq!(schmal.design(), ["groesse"]);
}

#[test]
fn a_balcony_needs_a_door_in_reach() {
    let balkon = |b: Bau| b.mit(AUSSEN, [-3.0, 0.0, -4.2], [3.0, 0.25, -3.0]);
    assert_eq!(balkon(Bau::neu(1)).design(), ["balkon_ohne_tuer"]);
    let mut offen = balkon(Bau::leer(1))
        .mit(AUSSEN, [-3.0, 0.0, -3.0], [3.0, 0.25, 3.0])
        .mit(AUSSEN, [-3.0, 3.0, -3.0], [3.0, 3.25, 3.0])
        .mit(AUSSEN, [-3.0, 0.0, 2.75], [3.0, 3.0, 3.0])
        .mit(AUSSEN, [-3.0, 0.0, -3.0], [-2.75, 3.0, 3.0])
        .mit(AUSSEN, [2.75, 0.0, -3.0], [3.0, 3.0, 3.0])
        .mit(AUSSEN, [-3.0, 0.25, -3.1], [1.5, 1.25, -2.75]);
    offen.glas = kasten([-0.75, 1.25, -3.1], [0.75, 2.5, -3.0]);
    assert!(offen.design().is_empty(), "opening beside the window");
}

#[test]
fn only_new_defects_are_errors() {
    let stand = |v: Value| liste::lesen(&v);
    let bekannt = stand(json!({"a/b": {"zu": 2.0, "teils": 1}, "a/weg": {"zu": 1}}));
    let neu = stand(json!({"a/b": {"zu": 1, "teils": 2}, "a/neu": {"sprossen": 3}}));
    let (fehler, hinweise) = liste::vergleichen(&neu, &bekannt);
    assert_eq!(
        fehler,
        [
            "a/b: windows partly covered from inside: 2 (known: 1)",
            "a/neu: windows other bars inside: 3 (known: 0)"
        ]
    );
    assert_eq!(hinweise.len(), 2);
    assert!(liste::vergleichen(&bekannt, &bekannt).0.is_empty());
    assert_eq!(liste::vergleichen(&BTreeMap::new(), &bekannt).1.len(), 2);
}

#[test]
fn the_table_holds_the_windows_of_each_home() {
    let h = Bau::neu(1).kreuz(-3.1, -3.0).haus();
    let art = |v: Value| Art::lesen(&v);
    let ganz = art(json!({"ganz": true, "tueren": [{"richtung": [0.0, 1.0]}]}));
    let zeile = tabelle::zeile(&h, &ganz, &fenster::alle(&h));
    // Seen from a door in the opposite wall the window lies in the back wall.
    let w = &zeile[1]["0"][0];
    assert_eq!(w[0], json!(HINTEN));
    assert!((w[1].as_f64().unwrap() + w[2].as_f64().unwrap() - 1.0).abs() < 0.01);
    assert_eq!((&w[6], &w[7]), (&json!(1), &json!(1)));
    let seite = art(json!({"ganz": true, "tueren": [{"richtung": [1.0, 0.0]}]}));
    let zeile = tabelle::zeile(&h, &seite, &fenster::alle(&h));
    // Entered towards -x, the plan's x axis points to -z ... where the window is.
    assert_eq!(zeile[1]["0"][0][0], json!(LINKS));
}

#[test]
fn a_window_band_is_shared_by_the_homes_behind_it() {
    let mut b = Bau::leer(1);
    b.extras.clear();
    b.extras.insert("etagen".into(), json!(2));
    b.extras.insert("etagenhoehe_m".into(), json!(3.0));
    b.glas = kasten([3.9, 4.25, -8.0], [4.0, 5.5, 8.0]);
    let h = b.haus();
    let art = Art::lesen(&json!({"erzeugt": true, "rect": [-3.9, -8.0, 3.9, 8.0]}));
    let zeile = tabelle::zeile(&h, &art, &fenster::alle(&h));
    let zahl = |nr: &str| zeile[1][nr].as_array().map_or(0, Vec::len);
    // Units 1-3 on the left side, 4-6 on the right one; the pane is seen from both sides.
    assert!(["4", "5", "6"].iter().all(|nr| zahl(nr) >= 1), "{zeile}");
}

/// Flats beside the hallway count, stairs and store rooms on it do not: a rebuilt house keeps
/// the numbers of its flats, and so the addresses of those already bought.
#[test]
fn stairs_and_stores_on_the_hallway_get_no_flat_number() {
    let raum = |typ: &str, einheit: &str, x: [f64; 2], y: [f64; 2]| json!({"etage": 1, "typ": typ, "einheit": einheit, "boden_z": 3.25, "x": x, "y": y});
    let mut bucht = raum("wohnen", "vorn0", [-1.0, 1.0], [2.0, 2.5]);
    bucht["nische"] = json!(true);
    let raeume = json!([
        {"etage": 0, "typ": "lobby", "einheit": "lobby", "boden_z": 0.25,
            "x": [-3.0, 3.0], "y": [-3.0, 3.0]},
        raum("flur", "flur", [-2.5, 2.5], [-0.5, 1.75]),
        raum("treppenhaus", "treppe", [-2.5, 0.5], [-6.0, -0.75]),
        raum("lager", "haus1", [1.0, 2.5], [-6.0, -0.75]),
        raum("wohnen", "hinten_l0", [-5.5, -2.75], [-1.75, 2.25]),
        bucht,
        raum("schlafen", "vorn0", [2.75, 4.0], [0.0, 1.5]),
    ]);
    let mut b = Bau::leer(1);
    b.extras.insert("raeume".into(), json!(raeume.to_string()));
    let art = Art::lesen(&json!({"tueren": [{"richtung": [0.0, -1.0]}]}));
    let homes = einheiten::einheiten(&b.haus(), &art, 1, None);
    let wer: Vec<_> = homes
        .iter()
        .map(|e| (e.nr, e.name.as_str(), e.rein))
        .collect();
    // The bay of vorn0 is longer on the wall but only a niche: its bedroom has the door.
    assert_eq!(
        wer,
        [(1, "hinten_l0", [-1.0, 0.0]), (2, "vorn0", [1.0, 0.0])]
    );
}
