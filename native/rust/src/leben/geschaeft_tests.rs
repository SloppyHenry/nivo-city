//! Tests of the shop catalog, the purchase rule and where shops stand.

use std::collections::HashSet;

use serde_json::{Value, json};

use super::geschaeft::{self, ARTEN, AUTOMAT, PLATTEN, Weigerung, kaufen, offen};
use super::geschaeft_ort::{Gebaeude, verteilen};
use super::{Fehler, Leben, inventar, lesen::lesen, musik};

const OFFENE_ARTEN: [&str; 9] = [
    "ramen",
    "moebel",
    "kleidung",
    "schallplatten",
    "lebensmittel",
    "friseur",
    "tierbedarf",
    "tauchen",
    AUTOMAT,
];

fn figur() -> Value {
    json!({
        "version": 1, "seed": -1, "ausdruck": "froh", "groesse": 1.0, "accessoires": [],
        "teile": {"kopf": "crt", "frisur": "kurz", "kopfbedeckung": "cap", "oberteil": "tshirt",
                  "jacke": "keine", "hose": "hose", "schuhe": "sneaker"},
        "farben": {"haar": 1, "jacke": 8, "oberteil": 2},
        "outfit": "casual_m",
    })
}

#[test]
fn the_catalog_is_complete_and_sane() {
    let ids: HashSet<&str> = ARTEN.iter().map(|a| a.id.as_str()).collect();
    assert_eq!(ids.len(), ARTEN.len());
    for id in OFFENE_ARTEN {
        let art = geschaeft::art(id).unwrap();
        assert!(!art.sortiment.is_empty(), "{id} has no goods");
        assert!(art.oeffnet >= 0.0 && art.schliesst <= 24.0, "{id}");
    }
    let mut waren = HashSet::new();
    for art in ARTEN.iter() {
        for w in &art.sortiment {
            assert!(w.preis > 0 && !w.name.is_empty() && w.max >= 1, "{}", w.id);
            assert!(
                [
                    "gegenstand",
                    "verzehr",
                    "kleidung",
                    "friseur",
                    "platte",
                    "moebel"
                ]
                .contains(&w.art.as_str())
            );
            if w.art == "gegenstand" {
                // The shop never pays back more than it takes.
                let def = inventar::gegenstand(&w.id).expect("item in gegenstaende.json");
                assert!(w.preis > def.preis, "{} is cheaper than its resale", w.id);
            } else if w.art != "verzehr" && w.art != "moebel" {
                // Pubs and clubs pour the same drinks; big devices also stand in the
                // furniture store.
                assert!(waren.insert(w.id.clone()), "{} twice", w.id);
            }
            if w.art == "kleidung" || w.art == "friseur" {
                assert!(w.teil.is_some() || w.farbe.is_some(), "{}", w.id);
            }
        }
    }
    let platten = &geschaeft::art(PLATTEN).unwrap().sortiment;
    assert_eq!(platten.len(), musik::KATALOG.sender.len());
}

#[test]
fn the_pet_supplies_sell_the_pet_items() {
    let art = geschaeft::art("tierbedarf").unwrap();
    for id in ["tierfutter", "leckerli", "leine"] {
        assert!(art.sortiment.iter().any(|w| w.id == id), "{id}");
    }
}

#[test]
fn opening_hours_wrap_past_midnight() {
    let ramen = geschaeft::art("ramen").unwrap();
    assert!(offen(ramen, 23.0) && offen(ramen, 2.0) && !offen(ramen, 12.0));
    let spaeti = geschaeft::art("lebensmittel").unwrap();
    assert!(offen(spaeti, 4.0) && offen(spaeti, 15.5));
    let mode = geschaeft::art("kleidung").unwrap();
    assert!(offen(mode, 23.9) && !offen(mode, 3.0));
}

#[test]
fn buying_items_books_stacks_and_checks_cash() {
    let mut leben = Leben::neu(0);
    let k = kaufen(&mut leben, "ramen", "ramen", 2, 100, 22.0, &figur()).unwrap();
    assert_eq!((k.kosten, k.avatar.clone()), (18, None));
    assert_eq!(inventar::anzahl(&leben, "ramen"), 2);
    let vorher = leben.clone();
    let arm = kaufen(&mut leben, "ramen", "ramen", 1, 5, 22.0, &figur());
    assert_eq!(arm, Err(Weigerung::Leben(Fehler::ZuWenigGeld)));
    let voll = kaufen(&mut leben, "ramen", "ramen", 4, 999, 22.0, &figur());
    assert_eq!(voll, Err(Weigerung::Leben(Fehler::InventarVoll)));
    assert_eq!(
        kaufen(&mut leben, "ramen", "ramen", 0, 99, 22.0, &figur()),
        Err(Weigerung::MengeFalsch)
    );
    assert_eq!(
        kaufen(&mut leben, "ramen", "brot", 1, 99, 22.0, &figur()),
        Err(Weigerung::WareUnbekannt)
    );
    assert_eq!(
        kaufen(&mut leben, "raumhafen", "brot", 1, 99, 22.0, &figur()),
        Err(Weigerung::LadenUnbekannt)
    );
    let zu = kaufen(&mut leben, "ramen", "ramen", 1, 99, 12.0, &figur());
    assert_eq!(zu, Err(Weigerung::Geschlossen(17, 6)));
    assert!(zu.unwrap_err().text().contains("17"));
    assert_eq!(leben, vorher);
    kaufen(&mut leben, AUTOMAT, "limo", 1, 99, 4.0, &figur()).unwrap();
}

#[test]
fn clothes_are_owned_worn_and_put_on_again_for_free() {
    let mut leben = Leben::neu(0);
    let k = kaufen(
        &mut leben,
        "kleidung",
        "bomber_lila",
        1,
        500,
        20.0,
        &figur(),
    )
    .unwrap();
    assert_eq!(k.kosten, 120);
    let neu = k.avatar.unwrap();
    assert_eq!(
        (
            neu["teile"]["jacke"].clone(),
            neu["farben"]["jacke"].clone()
        ),
        (json!("bomber"), json!(4))
    );
    assert!(
        neu.get("outfit").is_none(),
        "the fixed outfit would hide the jacket"
    );
    assert_eq!(leben.sammlung, vec!["bomber_lila".to_string()]);
    let schon = kaufen(&mut leben, "kleidung", "bomber_lila", 1, 500, 20.0, &neu);
    assert_eq!(schon, Err(Weigerung::TraegstDuSchon));
    let wieder = kaufen(&mut leben, "kleidung", "bomber_lila", 1, 0, 20.0, &figur()).unwrap();
    assert_eq!(wieder.kosten, 0);
    assert_eq!(leben.sammlung.len(), 1);
    let edel = kaufen(
        &mut leben,
        "kleidung",
        "mantel_bordeaux",
        1,
        999,
        20.0,
        &figur(),
    );
    assert_eq!(edel, Err(Weigerung::Leben(Fehler::AnsehenZuNiedrig)));
    let kaputt = kaufen(
        &mut leben,
        "kleidung",
        "hoodie_rost",
        1,
        999,
        20.0,
        &json!({"seed": 4}),
    );
    assert_eq!(kaputt, Err(Weigerung::FigurFehlt));
}

#[test]
fn swimwear_is_a_whole_outfit_and_diving_gear_is_worn_beside_it() {
    let mut leben = Leben::neu(0);
    let mut kauf = |id: &str, geld: i64, figur: &Value| {
        kaufen(&mut leben, "tauchen", id, 1, geld, 20.0, figur)
    };
    let anzug = kauf("neopren_lang", 999, &figur()).unwrap().avatar.unwrap();
    assert_eq!(anzug["outfit"], "neopren_lang");
    assert_eq!(anzug["farben"]["oberteil"], 8);
    assert_eq!(anzug["farben"]["jacke"], 2, "the trim comes with it");
    let k = kauf("tauchermaske", 999, &anzug).unwrap();
    let maske = k.avatar.unwrap();
    assert_eq!((k.kosten, &maske["outfit"]), (35, &json!("neopren_lang")));
    assert_eq!(maske["accessoires"], json!(["tauchermaske"]));
    let ab = kauf("tauchermaske", 0, &maske).unwrap();
    assert_eq!((ab.kosten, ab.text.as_str()), (0, "Tauchermaske abgelegt"));
    assert_eq!(ab.avatar.unwrap()["accessoires"], json!([]));
    let mut fremd = figur();
    fremd["accessoires"] = json!(["schnorchel"]);
    assert_eq!(
        kauf("schnorchel", 999, &fremd),
        Err(Weigerung::TraegstDuSchon),
        "worn but not owned: nothing to pay for"
    );
}

#[test]
fn the_hairdresser_changes_hair_and_takes_the_hat_off() {
    let mut leben = Leben::neu(0);
    let k = kaufen(
        &mut leben,
        "friseur",
        "schnitt_irokese",
        1,
        99,
        15.0,
        &figur(),
    )
    .unwrap();
    let neu = k.avatar.unwrap();
    assert_eq!(neu["teile"]["frisur"], "irokese");
    assert_eq!(neu["teile"]["kopfbedeckung"], "keine");
    assert_eq!(neu["outfit"], "casual_m", "a haircut keeps the outfit");
    let pink = kaufen(&mut leben, "friseur", "farbe_pink", 1, 99, 15.0, &neu).unwrap();
    assert_eq!(pink.avatar.unwrap()["farben"]["haar"], 5);
    assert!(leben.sammlung.is_empty(), "a service is not owned");
}

#[test]
fn records_are_collected_once_and_survive_saving() {
    let mut leben = Leben::neu(0);
    let id = format!("platte_{}", musik::KATALOG.sender[0].id);
    kaufen(&mut leben, PLATTEN, &id, 1, 99, 20.0, &figur()).unwrap();
    assert_eq!(
        kaufen(&mut leben, PLATTEN, &id, 1, 99, 20.0, &figur()),
        Err(Weigerung::SchonGekauft)
    );
    let mut gespeichert = json!(leben);
    gespeichert["sammlung"].as_array_mut().unwrap().extend([
        json!("raumschiff"),
        json!(id.clone()),
        json!(3),
    ]);
    assert_eq!(lesen(&gespeichert, 0).sammlung, vec![id]);
    assert!(json!(Leben::neu(0)).get("sammlung").is_none());
}

fn haus(modell: &str, x: f64) -> Gebaeude {
    Gebaeude {
        modell: modell.into(),
        x,
        z: 0.0,
        ox: 0.0,
        oz: 1.0,
        breite: 1.2,
    }
}

#[test]
fn no_shop_moves_into_the_power_station() {
    let g: Vec<Gebaeude> = ["kw_reaktor", "kw_halle", "kw_kontrolle"]
        .iter()
        .enumerate()
        .map(|(i, m)| haus(&format!("kraftwerk/{m}"), i as f64 * 60.0))
        .collect();
    assert!(verteilen(&g).is_empty());
}

/// The home version of a shop keeps its name on the model, but nothing is sold there.
#[test]
fn no_shop_opens_in_a_home() {
    let g: Vec<Gebaeude> = [
        "altstadt/haus_baecker_wohnen",
        "altstadt/haus_buch_wohnen",
        "kulturmeile/plattenladen_wohnen",
        "koreatown/kosmetik_wohnen",
        "haeuser/stadthaus_laden_wohnen",
    ]
    .iter()
    .enumerate()
    .map(|(i, m)| haus(m, 40.0 * i as f64))
    .collect();
    assert!(verteilen(&g).iter().all(|o| o.art == AUTOMAT));
}

fn stadt() -> Vec<Gebaeude> {
    let mut g = vec![
        haus("laeden/friseur", 0.0),
        haus("kulturmeile/plattenladen", 50.0),
        haus("chinatown/dimsum", 100.0),
        haus("laeden/kleidung_solide", 150.0),
        haus("haeuser/stadthaus_laden", 200.0),
        haus("baeume/eiche", 250.0),
    ];
    for i in 0..40 {
        g.push(haus(
            if i % 2 == 0 {
                "aemter/rathaus"
            } else {
                "haeuser/stadthaus_wohnen"
            },
            300.0 + f64::from(i) * 30.0,
        ));
    }
    g
}

#[test]
fn shops_take_fitting_buildings_and_every_kind_exists() {
    let g = stadt();
    let orte = verteilen(&g);
    let bei = |art: &str| -> Vec<&str> {
        orte.iter()
            .filter(|o| o.art == art)
            .map(|o| g[o.gebaeude].modell.as_str())
            .collect()
    };
    assert_eq!(bei("friseur"), vec!["laeden/friseur"]);
    assert_eq!(bei("schallplatten"), vec!["kulturmeile/plattenladen"]);
    assert_eq!(bei("ramen"), vec!["chinatown/dimsum"]);
    assert_eq!(bei("kleidung"), vec!["laeden/kleidung_solide"]);
    assert_eq!(bei("lebensmittel"), vec!["haeuser/stadthaus_laden"]);
    assert_eq!(
        bei("tierbedarf"),
        vec!["aemter/rathaus"],
        "falls back to another building"
    );
    assert_eq!(bei(AUTOMAT).len(), 2);
    assert!(orte.iter().all(|o| g[o.gebaeude].modell != "baeume/eiche"));
    let gebaeude: HashSet<usize> = orte.iter().map(|o| o.gebaeude).collect();
    assert_eq!(gebaeude.len(), orte.len(), "one place per building");
    let ids: HashSet<&str> = orte.iter().map(|o| o.id.as_str()).collect();
    assert_eq!(ids.len(), orte.len());
    let friseur = orte.iter().find(|o| o.art == "friseur").unwrap();
    assert_eq!(
        (friseur.x, friseur.z),
        (0.0, 1.5),
        "the counter spot is in front of the door"
    );
}

/// The special shops need a building of theirs or a free shop room.
#[test]
fn special_shops_take_their_own_house_or_a_free_shop_room() {
    let mut g = stadt();
    assert!(verteilen(&g).iter().all(|o| o.art != "apotheke"));
    g.push(haus("stadtbauten/supermarkt", 1500.0));
    g.push(haus("stadtbauten/kaufhaus", 1600.0));
    for x in [1620.0, 1640.0, 1660.0, 1680.0] {
        g.push(haus("slums/huette_laden", x));
    }
    for i in 0..30 {
        g.push(haus(
            "haeuser/stadthaus_laden",
            1700.0 + f64::from(i) * 20.0,
        ));
    }
    let orte = verteilen(&g);
    let modell = |art: &str| {
        let o = orte.iter().find(|o| o.art == art);
        g[o.unwrap_or_else(|| panic!("{art}")).gebaeude]
            .modell
            .as_str()
    };
    assert_eq!(modell("supermarkt"), "stadtbauten/supermarkt");
    assert_eq!(modell("kaufhaus"), "stadtbauten/kaufhaus");
    assert_eq!(modell("elektro"), "slums/huette_laden", "a big room");
    for art in ARTEN.iter().filter(|a| a.nur_passend) {
        assert!(orte.iter().any(|o| o.art == art.id), "{}", art.id);
    }
    assert_eq!(modell("apotheke"), "haeuser/stadthaus_laden");
}

#[test]
fn the_price_level_makes_the_same_goods_cheaper_or_dearer() {
    let preis = |art: &str, ware: &str| {
        let a = geschaeft::art(art).unwrap();
        a.sortiment.iter().find(|w| w.id == ware).unwrap().preis
    };
    assert!(preis("discounter", "muesli") < preis("supermarkt", "muesli"));
    assert!(preis("bioladen", "muesli") > preis("supermarkt", "muesli"));
    assert!(preis("feinkost", "wein_rot") > preis("wein", "wein_rot"));
    for art in ARTEN.iter() {
        let a = &art.form;
        let formen = [
            "regal",
            "theke",
            "kleidung",
            "elektro",
            "ausstellung",
            "friseur",
            "karte",
        ];
        assert!(formen.contains(&a.as_str()), "{}: {a}", art.id);
        assert!(["", "korb", "wagen"].contains(&art.koerbe.as_str()));
        for w in &art.sortiment {
            assert!(w.preis > 0 && !w.name.is_empty(), "{} {}", art.id, w.id);
        }
    }
}

/// Pubs and clubs sell drinks at their own counters; the other shops stay where they were.
#[test]
fn pubs_have_counters_and_change_no_other_shop() {
    let mut g = stadt();
    let vorher: Vec<String> = verteilen(&g).into_iter().map(|o| o.id).collect();
    g.push(haus("nachtleben/livemusik", 700.0));
    g.push(haus("nachtleben/rooftop_bar", 760.0));
    let orte = verteilen(&g);
    let ids: Vec<String> = orte.iter().map(|o| o.id.clone()).collect();
    assert_eq!(ids[..vorher.len()], vorher[..]);
    let neu = &orte[vorher.len()..];
    let arten: Vec<&str> = neu.iter().map(|o| o.art.as_str()).collect();
    assert_eq!(arten, ["club", "bar", "bar"]);
    // Facing +z the house is turned round: the counter on its left side lies at +x.
    assert!(neu[0].x > 703.0 && neu[0].x < 705.0, "{:?}", neu[0]);
    assert!(neu[0].z < -4.0 && neu[0].z > -14.0, "{:?}", neu[0]);
    assert!(neu[2].hoch > 12.0, "the roof bar is on the roof");
    let mut leben = Leben::neu(0);
    let bier = |l: &mut Leben, h: f64| geschaeft::kaufen(l, "bar", "bier", 1, 50, h, &figur());
    assert!(bier(&mut leben, 23.0).is_ok());
    assert!(bier(&mut leben, 9.0).is_err(), "closed in the morning");
    assert_eq!(inventar::anzahl(&leben, "bier"), 0, "drunk at once");
    for art in ["bar", "club"] {
        let karte = &geschaeft::art(art).unwrap().sortiment;
        assert!(
            karte
                .iter()
                .all(|w| w.art == "verzehr" && !w.name.is_empty())
        );
    }
}

#[test]
fn the_order_of_buildings_does_not_matter() {
    let g = stadt();
    let mut umgedreht = g.clone();
    umgedreht.reverse();
    let ids = |orte: Vec<super::geschaeft_ort::Ort>| -> Vec<String> {
        let mut v: Vec<String> = orte.into_iter().map(|o| o.id).collect();
        v.sort();
        v
    };
    assert_eq!(ids(verteilen(&g)), ids(verteilen(&umgedreht)));
    assert!(verteilen(&[]).is_empty());
}

#[test]
fn the_furniture_shop_sells_the_shop_way_at_catalog_price() {
    let art = geschaeft::art(geschaeft::MOEBEL).unwrap();
    let angebote = crate::leben::moebel_angebot::angebote("geschaeft");
    assert_eq!(art.sortiment.len(), angebote.len());
    let w = &art.sortiment[0];
    assert_eq!(super::geschaeft_kasse::stueckpreis(w, 300), w.preis);
    let mut leben = Leben::neu(0);
    let nein = geschaeft::kaufen(&mut leben, "moebel", &w.id, 1, 99_999, 12.0, &figur());
    assert!(
        nein.is_err(),
        "furniture is bought through the apartment rules"
    );
}
