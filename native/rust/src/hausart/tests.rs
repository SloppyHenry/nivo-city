use std::collections::BTreeSet;
use std::path::{Path, PathBuf};

use serde_json::{Value, json};

use super::*;

pub(super) fn projekt(pfad: &str) -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../..")
        .join(pfad)
}

pub(super) fn lesen(pfad: &Path) -> Value {
    let text = std::fs::read_to_string(pfad).unwrap_or_else(|e| panic!("{pfad:?}: {e}"));
    serde_json::from_str(&text).unwrap_or_else(|e| panic!("{pfad:?}: {e}"))
}

fn wunsch(v: Value) -> Wunsch {
    serde_json::from_value(v).expect("changes")
}

fn laden(modell: &str, v: Value) -> Laden {
    haus(modell, &wunsch(v)).unwrap().laden.unwrap()
}

/// The maps that ship with the game.
pub(super) fn karten() -> Vec<PathBuf> {
    let mut out = vec![
        projekt("resources/menu/city/karte.json"),
        projekt("tests/data/map_mcp_sample/karte.json"),
    ];
    for e in std::fs::read_dir(projekt("resources/karten")).unwrap() {
        let k = e.unwrap().path().join("karte.json");
        if k.is_file() {
            out.push(k);
        }
    }
    out
}

#[test]
fn every_model_stands_in_exactly_one_list() {
    let d = &*DATEI;
    let alle: Vec<&String> = (d.laeden.keys())
        .chain(&d.wohnhaeuser)
        .chain(&d.sonderbauten)
        .chain(&d.keine_haeuser)
        .collect();
    let menge: BTreeSet<&String> = alle.iter().copied().collect();
    assert_eq!(alle.len(), menge.len(), "a model stands in two lists");
    let meta = lesen(&projekt("resources/world/building_meta.json"));
    let modelle = meta["models"].as_object().unwrap();
    for m in modelle.keys() {
        let gruppe = m.split('/').next().unwrap().to_string();
        let ohne = d.gruppen_ohne_haeuser.contains(&gruppe);
        assert!(ohne != menge.contains(m), "{m}: not assigned, or twice");
    }
    for m in menge {
        assert!(modelle.contains_key(m), "{m}: no such model");
    }
}

#[test]
fn every_kind_of_shop_has_a_business_of_its_own() {
    for a in crate::leben::geschaeft::ARTEN
        .iter()
        .filter(|a| a.id != "automat")
    {
        let hat = geschaefte().values().any(|g| g.waren == a.id);
        assert!(hat, "{}: its goods would stand under another sign", a.id);
    }
}

#[test]
fn every_shop_is_complete() {
    let schilder = lesen(&projekt("resources/config/city_neon_signs.json"));
    let motiv = |name: &str, kind: &str| {
        name.is_empty()
            || (schilder.as_array().unwrap().iter()).any(|s| s["name"] == name && s["kind"] == kind)
    };
    for (id, g) in geschaefte() {
        assert!(!g.de.is_empty() && !g.en.is_empty(), "{id}");
        assert!(motiv(&g.vorne, "band"), "{id}: {}", g.vorne);
        assert!(motiv(&g.seitlich, "blade"), "{id}: {}", g.seitlich);
        for t in [&g.de, &g.en] {
            let platz = !g.seitlich.is_empty() || t.chars().count() <= MAX_TEXT_SEITLICH;
            assert!(platz, "{id}: {t} is too long for the upright sign");
        }
        let waren = g.waren.is_empty() || crate::leben::geschaeft::art(&g.waren).is_some();
        assert!(waren, "{id}: {}", g.waren);
    }
    for (m, s) in &DATEI.laeden {
        assert!(geschaefte().contains_key(&s.geschaeft), "{m}");
        for g in &s.auswahl {
            let g = geschaefte().get(g).unwrap_or_else(|| panic!("{m}: {g}"));
            assert!(!g.waren.is_empty() && !g.namen.is_empty(), "{m}: {}", g.de);
        }
        assert!(FARBEN.contains(&s.farbe.as_str()), "{m}");
        assert!(s.vorne || s.seitlich, "{m}: a shop without any sign");
        for t in [&s.de, &s.en] {
            assert!((1..=MAX_TEXT).contains(&t.chars().count()), "{m}: {t}");
        }
    }
}

#[test]
fn no_home_on_any_map_has_advertising_and_every_shop_has_a_business() {
    let neon: crate::neon::Config =
        serde_json::from_value(lesen(&projekt("resources/config/city_neon.json"))).unwrap();
    let mut gezaehlt = 0;
    for pfad in karten() {
        let karte = lesen(&pfad);
        for h in karte["gebaeude"]["gesetzt"].as_array().unwrap() {
            let modell = h["key"].as_str().unwrap();
            let v = h.get(KEY).cloned().unwrap_or(json!({}));
            let Some(h) = haus(modell, &wunsch(v)) else {
                continue;
            };
            gezaehlt += 1;
            assert_eq!(h.art == Art::Laden, h.laden.is_some(), "{modell}");
            if let Some(l) = &h.laden {
                assert!(geschaefte().contains_key(&l.geschaeft), "{modell}");
            }
        }
    }
    assert!(gezaehlt > 50, "only {gezaehlt} houses");
    // The planner puts any model into a generated city, so all homes are checked.
    for m in &DATEI.wohnhaeuser {
        let l = neon.level(m);
        assert_eq!([l.blade, l.band, l.board, l.roof], [0.0; 4], "{m}");
    }
}

#[test]
fn a_map_changes_only_what_it_names() {
    let normal = laden("altstadt/haus_buch", json!({}));
    assert_eq!(normal.geschaeft, "buchladen");
    assert_eq!(normal.vorne.as_ref().unwrap().motiv, "quer_buecherei");
    assert!(normal.wohnungen && normal.wohnungen_moeglich);
    let anders = laden(
        "altstadt/haus_buch@4,-8",
        json!({"wohnungen": false, "vorne": {"farbe": "pink", "text": " Leselicht "}, "seitlich": {"an": false}}),
    );
    let vorne = anders.vorne.unwrap();
    assert_eq!(
        (vorne.de.as_str(), vorne.farbe.as_str()),
        ("Leselicht", "pink")
    );
    assert_eq!(vorne.motiv, normal.vorne.unwrap().motiv);
    assert!(anders.seitlich.is_none() && !anders.wohnungen);
}

#[test]
fn another_business_brings_its_own_goods_motif_and_name() {
    let l = laden("altstadt/haus_buch", json!({"geschaeft": "blumen"}));
    let vorne = l.vorne.unwrap();
    assert_eq!(l.waren, "blumen");
    assert_eq!(vorne.motiv, "quer_blumen2");
    assert_eq!(vorne.de, geschaefte()["blumen"].de);
}

#[test]
fn nonsense_falls_back_to_the_standard_and_is_reported() {
    let v = json!({
        "geschaeft": "raumhafen",
        "vorne": {"motiv": "hoch_bar2", "farbe": "white", "text": "x".repeat(99)},
    });
    assert_eq!(pruefen("altstadt/haus_buch", &v).len(), 4);
    assert_eq!(
        laden("altstadt/haus_buch", v),
        laden("altstadt/haus_buch", json!({}))
    );
    assert_eq!(pruefen("altstadt/haus_buch", &json!({"dach": 1})).len(), 1);
    assert!(pruefen("altstadt/haus_buch", &json!({})).is_empty());
}

#[test]
fn homes_and_special_buildings_take_no_signs() {
    let v = json!({"vorne": {"an": true, "text": "Bar"}});
    for (m, a) in [
        ("haeuser/stadthaus_wohnen", Art::Wohnhaus),
        ("campus/wohnheim", Art::Wohnhaus),
        ("wahrzeichen/rathaus", Art::Sonderbau),
        ("broadway/insel_flach", Art::Sonderbau),
    ] {
        let h = haus(m, &wunsch(v.clone())).unwrap();
        assert_eq!((h.art, h.laden), (a, None), "{m}");
        assert_eq!(pruefen(m, &v).len(), 1, "{m}");
    }
    assert!(!reklame_erlaubt("haeuser/stadthaus_wohnen@1,2"));
    assert_eq!(art("baeume/eiche"), None);
}

#[test]
fn flats_only_where_there_are_floors() {
    let l = laden("stadtbauten/supermarkt", json!({"wohnungen": true}));
    assert!(!l.wohnungen && !l.wohnungen_moeglich);
}

#[test]
fn hotels_hospital_town_halls_and_broadway_have_no_flats() {
    for id in [
        "hochhaeuser/hotel_neon@10,-20",
        "bahnhofsviertel/hotel_luna",
        "bahnhofsviertel/motel",
        "kulturmeile/rathaus_klein",
        "oeffentlich/krankenhaus@1,2",
        "wahrzeichen/rathaus",
        "broadway/insel_trapez_l@0,0",
        "stadtbauten/supermarkt",
    ] {
        assert!(!hat_wohnungen(id), "{id}");
    }
    for id in [
        "hochhaeuser/mt_wohn@10,-20",
        "altstadt/haus_erker",
        "altstadt/haus_erker_wohnen",
        "hochhaeuser/podium",
        "wolkenkratzer/wk_glas@1,2",
        "altstadt/no_longer_there",
        "",
    ] {
        assert!(hat_wohnungen(id), "{id}");
    }
}

/// Nobody loses a home: every model with flats on its floors is one of them, apart from the
/// ones that only have rooms.
#[test]
fn every_model_with_counted_flats_has_flats() {
    let zahlen = lesen(&projekt("resources/interiors/einheiten.json"));
    let mit: Vec<&String> = (zahlen.as_object().unwrap().iter())
        .filter(|(m, v)| art(m).is_some() && v.as_array().is_some_and(|a| !a.is_empty()))
        .map(|(m, _)| m)
        .collect();
    assert!(mit.len() > 40);
    let ohne: Vec<_> = mit.iter().filter(|m| !hat_wohnungen(m)).collect();
    assert!(ohne.is_empty(), "{ohne:?}");
}

#[test]
fn the_upright_sign_shows_its_motif_or_the_kind_of_business() {
    let buch = laden("altstadt/haus_buch", json!({})).seitlich.unwrap();
    assert_eq!((buch.motiv.as_str(), buch.de.as_str()), ("hoch_buch", ""));
    let uhr = laden("altstadt/haus_erker", json!({"seitlich": {"an": true}}));
    let uhr = uhr.seitlich.unwrap();
    assert_eq!((uhr.motiv.as_str(), uhr.de.as_str()), ("hoch_uhren", ""));
    let ohne = json!({"geschaeft": "baeckerei", "seitlich": {"an": true}});
    let ohne = laden("altstadt/haus_erker", ohne).seitlich.unwrap();
    let de = geschaefte()["baeckerei"].de.as_str();
    assert_eq!((ohne.motiv.as_str(), ohne.de.as_str()), ("", de));
    let lang = json!({"seitlich": {"text": "Buchhandlung Seite 9"}});
    assert_eq!(pruefen("altstadt/haus_buch", &lang).len(), 1);
}

#[test]
fn every_further_name_fits_on_the_sign_and_exists_once() {
    let mut namen = BTreeSet::new();
    for (id, g) in geschaefte() {
        for n in &g.namen {
            assert!(FARBEN.contains(&n.farbe.as_str()), "{id}: {}", n.farbe);
            for t in [&n.de, &n.en] {
                assert!((1..=MAX_TEXT).contains(&t.chars().count()), "{id}: {t}");
            }
            assert!(namen.insert(&n.de), "{id}: {} twice", n.de);
        }
    }
}

#[test]
fn a_frequent_model_gets_different_shops_that_stay_at_their_place() {
    let am = |x: i32, v: Value| laden(&format!("altstadt/haus_erker@{},{}", x * 14, -x), v);
    let mut arten = std::collections::BTreeMap::new();
    let mut namen = std::collections::BTreeMap::new();
    for x in 0..450 {
        let l = am(x, json!({}));
        assert_eq!(l, am(x, json!({})));
        *arten.entry(l.geschaeft).or_insert(0) += 1;
        *namen.entry(l.vorne.unwrap().de).or_insert(0) += 1;
    }
    assert_eq!(arten.len(), 7);
    assert!(arten.values().all(|n| *n > 35), "{arten:?}");
    assert!(namen.values().all(|n| *n < 40), "{namen:?}");
    // Without a place the model shows its own standard, for the catalog.
    let ohne = laden("altstadt/haus_erker", json!({}));
    assert_eq!(ohne.vorne.unwrap().de, "Uhrmacher Zeiger");
    // Models with one fitting business keep it everywhere.
    let buch = laden("altstadt/haus_buch@40,-7", json!({}));
    assert_eq!(buch.vorne.unwrap().de, "Buchhandlung Seite 9");
}

#[test]
fn a_chosen_business_stays_wherever_the_house_stands() {
    for x in 0..60 {
        for g in ["buchladen", "uhren", "blumen"] {
            let modell = format!("altstadt/haus_erker@{x},3");
            let l = laden(&modell, json!({"geschaeft": g, "vorne": {"text": "Eigen"}}));
            assert_eq!(l.geschaeft, g);
            assert_eq!(l.vorne.unwrap().de, "Eigen");
        }
    }
}
