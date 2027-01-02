//! Tests of the shop plans and of shopping with one and two customers.

use std::collections::HashSet;

use serde_json::{Value, json};

use super::ablauf::LIEGENGELASSEN_S;
use super::absage::{Absage, Wer};
use super::kunde;
use super::laden::{Laden, NACHFUELLEN_S};
use super::plan::{self, Plan};
use super::wege::Wege;
use super::{Raum, WAREN, raeume, raum};
use crate::leben::geschaeft::{ARTEN, art};
use crate::leben::geschaeft_kasse::Kasse;
use crate::leben::{Leben, inventar};

const MARKT: &str = "stadtbauten/supermarkt";
const LOKAL: &str = "haeuser/stadthaus_laden";

fn figur() -> Value {
    json!({
        "version": 1, "seed": -1, "ausdruck": "froh", "groesse": 1.0, "accessoires": [],
        "teile": {"kopf": "crt", "frisur": "kurz", "kopfbedeckung": "cap", "oberteil": "tshirt",
                  "jacke": "keine", "hose": "hose", "schuhe": "sneaker"},
        "farben": {"haar": 1, "jacke": 8, "oberteil": 2},
        "outfit": "casual_m",
    })
}

/// Where one gets to in the rooms of `p` in the house `raum`, checked with the furniture itself.
fn erreicht(p: &Plan, raum: &Raum) -> Vec<Wege> {
    let koerper: Vec<[f64; 4]> = p
        .moebel
        .iter()
        .filter(|m| m.form != "podest")
        .map(|m| {
            let quer = (m.grad.rem_euclid(180.0) - 90.0).abs() < 1.0;
            let (b, t) = if quer { (m.t, m.b) } else { (m.b, m.t) };
            [m.x - b * 0.5, m.z - t * 0.5, m.x + b * 0.5, m.z + t * 0.5]
        })
        .collect();
    let mut da = vec![Wege::neu(p.raum, p.tuer[0], &koerper)];
    // The other rooms have a street door of their own.
    let mehr = raum.weitere.iter().filter(|_| !p.weitere.is_empty());
    da.extend(mehr.map(|r| Wege::neu(r.raum, r.tuer[0], &koerper)));
    da
}

#[test]
fn the_data_is_readable_and_every_item_has_a_size() {
    // Shops of the city, those furnished in the model included; offices and agencies in the
    // towers have no sales room.
    for m in [
        "altstadt/haus_baecker",
        "altstadt/haus_buch",
        "haeuser/stadthaus_laden",
        "slums/huette_laden",
        "stadtbauten/kaufhaus",
        "stadtbauten/supermarkt",
    ] {
        assert!(raeume().any(|(r, _)| r == m), "{m}");
    }
    assert!(raeume().count() > 20);
    for def in inventar::GEGENSTAENDE.iter().filter(|g| g.laden > 0) {
        assert!(WAREN.contains_key(&def.id), "{}", def.id);
    }
}

/// Server and clients compute the plan on their own.
#[test]
fn a_plan_is_always_the_same() {
    let a = art("supermarkt").unwrap();
    assert_eq!(plan::plan(MARKT, a), plan::plan(MARKT, a));
}

/// The mirror shows several pieces at once, nothing is bought.
#[test]
fn the_fitting_room_shows_what_is_carried() {
    let a = art("kleidung_guenstig").unwrap();
    let ids = ["g_tshirt_rot", "g_shorts"].map(String::from);
    let neu = kunde::anprobe(a, &figur(), ids.into_iter()).unwrap();
    assert_eq!(neu["teile"]["hose"], "shorts");
    assert_eq!(neu["teile"]["oberteil"], "tshirt");
    assert!(kunde::anprobe(a, &figur(), ["brot".to_string()].into_iter()).is_none());
}

/// Every kind in every sales room: one can walk to all goods and to the till.
#[test]
fn every_plan_can_be_walked() {
    let mut leer = Vec::new();
    for (nr, (modell, raum)) in raeume().enumerate() {
        // A third of the kinds per room, another one in the next.
        for a in ARTEN.iter().skip(nr % 3).step_by(3) {
            let Some(p) = plan::plan(modell, a) else {
                assert!(!a.begehbar(), "{modell} {}", a.id);
                continue;
            };
            let da = erreicht(&p, raum);
            let nah = |x: f64, z: f64, weit: f64| da.iter().any(|w| w.nah(x, z, weit));
            if p.kassen.is_empty() || p.faecher.is_empty() {
                leer.push(format!("{modell} {}", a.id));
            }
            for k in &p.kassen {
                assert!(
                    nah(k.kunde[0], k.kunde[1], 0.6),
                    "{modell} {}: till {k:?}",
                    a.id
                );
            }
            for f in &p.faecher {
                let weit = if f.bedient { 3.2 } else { 1.7 };
                assert!(nah(f.x, f.z, weit), "{modell} {}: {f:?}", a.id);
            }
        }
    }
    // Narrow rooms such as a record shop of 2 m depth cannot take every kind.
    assert!(leer.is_empty(), "no till or no goods: {leer:?}");
}

/// So many different goods a small shop has at least before some of its range may be missing.
const KLEINES_SORTIMENT: usize = 24;

/// In the rooms the kinds really get, all their goods are on the shelves; a small room without
/// space for everything has some of every group.
#[test]
fn the_shops_show_their_whole_range() {
    let eigene = [
        (MARKT, "supermarkt"),
        (MARKT, "discounter"),
        ("altstadt/haus_baecker", "baeckerei"),
        ("altstadt/haus_buch", "buchladen"),
        ("stadtbauten/kaufhaus", "kaufhaus"),
        ("laeden/elektronik", "elektro"),
        ("slums/huette_laden", "elektro"),
        ("laeden/kleidung_solide", "kleidung"),
        ("kulturmeile/plattenladen", "schallplatten"),
    ];
    let lokale = [
        "apotheke",
        "wein",
        "kaese",
        "feinkost",
        "metzger",
        "bioladen",
        "blumen",
        "kleidung_fein",
    ];
    let alle = eigene.into_iter().chain(lokale.map(|a| (LOKAL, a)));
    for (modell, id) in alle {
        let a = art(id).unwrap();
        let p = plan::plan(modell, a).unwrap();
        let da: HashSet<&str> = p.faecher.iter().map(|f| f.ware.as_str()).collect();
        let fehlt: Vec<&str> = a
            .sortiment
            .iter()
            .map(|w| w.id.as_str())
            .filter(|w| !da.contains(w))
            .collect();
        let gruppen: HashSet<&str> = (a.sortiment.iter())
            .filter(|w| da.contains(w.id.as_str()))
            .map(|w| w.gruppe.as_str())
            .collect();
        let klein = modell == LOKAL && da.len() >= KLEINES_SORTIMENT;
        let alles = (a.sortiment.iter()).all(|w| gruppen.contains(w.gruppe.as_str()));
        assert!(
            fehlt.is_empty() || klein && alles,
            "{id} in {modell} has {}, lacks {fehlt:?}",
            da.len()
        );
    }
}

fn laden(modell: &str, id: &str) -> Laden {
    let a = art(id).unwrap();
    Laden::neu(plan::plan(modell, a).unwrap(), a)
}

/// `id` at (x, z) with `bar` in the pocket.
fn wer<'a>(id: &'a str, at: [f64; 2], l: &'a Leben, a: &'a Value, bar: i64) -> Wer<'a> {
    Wer {
        id,
        x: at[0],
        z: at[1],
        leben: l,
        avatar: a,
        kasse: Kasse {
            bargeld: bar,
            stunde: 14.0,
            prozent: 100,
        },
        zeit: 0.0,
    }
}

fn fach(l: &Laden, ware: &str) -> (usize, [f64; 2]) {
    let i = l.plan.faecher.iter().position(|f| f.ware == ware).unwrap();
    (i, [l.plan.faecher[i].x, l.plan.faecher[i].z])
}

fn kasse(l: &Laden, art: &str) -> (usize, [f64; 2]) {
    let i = l.plan.kassen.iter().position(|k| k.art == art).unwrap();
    (i, [l.plan.kassen[i].kunde[0], l.plan.kassen[i].kunde[1]])
}

#[test]
fn from_the_shelf_to_the_till() {
    let mut l = laden(MARKT, "supermarkt");
    let (leben, a) = (Leben::neu(0), figur());
    let (i, at) = fach(&l, "apfel");
    let voll = l.bestand(i);
    let fern = wer("anna", [at[0] + 9.0, at[1]], &leben, &a, 50);
    assert_eq!(l.nehmen(&fern, i), Err(Absage::ZuWeit));
    let w = wer("anna", at, &leben, &a, 50);
    l.nehmen(&w, i).unwrap();
    l.nehmen(&w, i).unwrap();
    l.nehmen(&w, i).unwrap();
    assert_eq!(l.nehmen(&w, i), Err(Absage::HaendeVoll));
    l.zurueck(&w, "apfel").unwrap();
    assert_eq!(l.bestand(i), voll - 2);
    assert_eq!(l.bezahlen(&w), Err(Absage::NichtAnDerKasse));
    let (k, at) = kasse(&l, "band");
    let w = wer("anna", at, &leben, &a, 50);
    l.auflegen(&w, k).unwrap();
    let bon = l.bezahlen(&w).unwrap();
    assert_eq!(bon.kosten, 4);
    assert_eq!(inventar::anzahl(&bon.leben, "apfel"), 2);
    l.bezahlt("anna", 100.0);
    assert!(l.kunde("anna").is_none());
    assert_eq!(l.bestand(i), voll - 2, "sold");
    l.tick(100.0 + NACHFUELLEN_S);
    assert_eq!(l.bestand(i), voll - 1);
    l.tick(100.0 + 3.0 * NACHFUELLEN_S);
    assert_eq!(l.bestand(i), voll);
    assert!(l.ruht());
}

#[test]
fn a_cart_holds_more_and_self_service_scans_piece_by_piece() {
    // The furnished supermarket has no self-service till, a shop of the rules has one.
    let mut l = laden(MARKT, "discounter");
    let (leben, a) = (Leben::neu(0), figur());
    let korb = [l.plan.koerbe[0][0], l.plan.koerbe[0][1]];
    l.korb(&wer("anna", korb, &leben, &a, 50)).unwrap();
    let (i, at) = fach(&l, "wasser");
    let w = wer("anna", at, &leben, &a, 50);
    for _ in 0..5 {
        l.nehmen(&w, i).unwrap();
    }
    assert_eq!(
        l.korb(&wer("anna", korb, &leben, &a, 50)),
        Err(Absage::ErstLeeren)
    );
    let (k, at) = kasse(&l, "sb");
    let w = wer("anna", at, &leben, &a, 50);
    l.auflegen(&w, k).unwrap();
    let bob = wer("bob", at, &leben, &a, 50);
    assert_eq!(l.auflegen(&bob, k), Err(Absage::KasseBesetzt));
    assert_eq!(l.bezahlen(&w), Err(Absage::NochNichtGescannt));
    for rest in (0..5).rev() {
        assert_eq!(l.scannen(&w), Ok(rest));
    }
    assert_eq!(l.bezahlen(&w).unwrap().kosten, 10);
    let arm = wer("anna", at, &leben, &a, 9);
    let nein = l.bezahlen(&arm).unwrap_err();
    assert!(nein.text().contains("Bargeld"), "{}", nein.text());
    assert_eq!(l.kunde("anna").unwrap().stuecke.len(), 5, "nothing is lost");
}

/// Two customers, one last piece: only one of them gets it.
#[test]
fn nobody_gets_the_same_piece_twice() {
    let mut l = laden(MARKT, "supermarkt");
    let (leben, a) = (Leben::neu(0), figur());
    let (i, at) = fach(&l, "klopapier");
    for f in l.plan.faecher.iter_mut().filter(|f| f.ware == "klopapier") {
        f.platz = 1;
    }
    let anna = wer("anna", at, &leben, &a, 50);
    let bob = wer("bob", at, &leben, &a, 50);
    l.nehmen(&anna, i).unwrap();
    assert_eq!(l.nehmen(&bob, i), Err(Absage::Leer));
    assert_eq!(l.zurueck(&bob, "klopapier"), Err(Absage::NichtsDabei));
    l.zurueck(&anna, "klopapier").unwrap();
    l.nehmen(&bob, i).unwrap();
    let v = l.ansicht();
    assert_eq!(v["fehlt"], json!([[i, 1]]));
    assert_eq!(v["kunden"]["bob"]["stuecke"], json!([[i, false]]));
}

#[test]
fn leaving_without_paying_sets_off_the_alarm_and_costs_nothing() {
    let mut l = laden(MARKT, "supermarkt");
    let (leben, a) = (Leben::neu(0), figur());
    let (i, at) = fach(&l, "brot");
    let voll = l.bestand(i);
    let w = wer("anna", at, &leben, &a, 50);
    l.nehmen(&w, i).unwrap();
    assert!(!l.bewegt("anna", at[0], at[1]));
    assert!(
        !l.bewegt("anna", 0.0, l.plan.raum[1] - 0.4),
        "in the doorway"
    );
    assert!(l.bewegt("anna", 0.0, l.plan.raum[1] - 2.0));
    assert_eq!(l.bestand(i), voll);
    assert!(l.kunde("anna").is_none());
    let korb = [l.plan.koerbe[0][0], l.plan.koerbe[0][1]];
    l.korb(&wer("anna", korb, &leben, &a, 50)).unwrap();
    assert!(!l.bewegt("anna", 0.0, -30.0), "an empty basket is no theft");
    l.nehmen(&w, i).unwrap();
    l.tick(LIEGENGELASSEN_S + 1.0);
    assert!(l.ruht(), "left behind");
}

#[test]
fn closed_shops_sell_nothing_new_but_let_customers_pay() {
    let mut l = laden(MARKT, "supermarkt");
    let (leben, a) = (Leben::neu(0), figur());
    let (i, at) = fach(&l, "brot");
    let mut nachts = wer("anna", at, &leben, &a, 50);
    l.nehmen(&nachts, i).unwrap();
    nachts.kasse.stunde = 3.0;
    assert_eq!(l.nehmen(&nachts, i), Err(Absage::Geschlossen(7, 24)));
    let (k, at) = kasse(&l, "band");
    (nachts.x, nachts.z) = (at[0], at[1]);
    l.auflegen(&nachts, k).unwrap();
    assert_eq!(l.bezahlen(&nachts).unwrap().kosten, 3);
}

#[test]
fn the_staff_hands_goods_over_the_counter() {
    let mut l = laden(LOKAL, "apotheke");
    let (leben, a) = (Leben::neu(0), figur());
    let i = l.plan.faecher.iter().position(|f| f.bedient).unwrap();
    let (k, at) = kasse(&l, "theke");
    let f = &l.plan.faecher[i];
    let vor = super::auslage::gedreht(f.x, f.z, f.grad, 0.0, -1.2);
    let w = wer("anna", [vor.0, vor.1], &leben, &a, 99);
    for _ in 0..4 {
        l.nehmen(&w, i).unwrap();
    }
    let w = wer("anna", at, &leben, &a, 99);
    l.auflegen(&w, k).unwrap();
    assert!(l.bezahlen(&w).unwrap().kosten > 0);
}

#[test]
fn clothes_are_tried_on_bought_and_then_owned() {
    let mut l = laden("laeden/kleidung_solide", "kleidung_fein");
    let (mut leben, a) = (Leben::neu(0), figur());
    let (i, at) = fach(&l, "f_leder_braun");
    let w = wer("anna", at, &leben, &a, 900);
    l.nehmen(&w, i).unwrap();
    assert_eq!(l.nehmen(&w, i), Err(Absage::Hoechstens(1)));
    let kabine = [l.plan.kabinen[0][0], l.plan.kabinen[0][1]];
    l.kabine(&wer("anna", kabine, &leben, &a, 900), 0).unwrap();
    let bob = wer("bob", kabine, &leben, &a, 900);
    assert_eq!(l.kabine(&bob, 0), Err(Absage::KabineBesetzt));
    let (k, kat) = kasse(&l, "theke");
    let w = wer("anna", kat, &leben, &a, 900);
    l.auflegen(&w, k).unwrap();
    let bon = l.bezahlen(&w).unwrap();
    assert_eq!(bon.kosten, 380);
    let neu = bon.avatar.unwrap();
    assert_eq!(neu["teile"]["jacke"], "leder");
    l.bezahlt("anna", 0.0);
    leben = bon.leben;
    let w = wer("anna", at, &leben, &a, 0);
    assert_eq!(l.nehmen(&w, i), Err(Absage::GehoertDir));
    let an = l.anziehen(&w, i).unwrap();
    assert_eq!(
        (an.kosten, an.avatar.unwrap()["teile"]["jacke"].clone()),
        (0, json!("leder"))
    );
}

#[test]
fn big_devices_are_delivered_and_stay_on_show() {
    let mut l = laden("laeden/elektronik", "elektro");
    let (leben, a) = (Leben::neu(0), figur());
    let (i, at) = fach(&l, "waschmaschine");
    let w = wer("anna", at, &leben, &a, 500);
    l.nehmen(&w, i).unwrap();
    l.nehmen(&w, i).unwrap();
    assert_eq!(l.bestand(i), 1);
    let (k, kat) = kasse(&l, "theke");
    let w = wer("anna", kat, &leben, &a, 500);
    l.auflegen(&w, k).unwrap();
    let bon = l.bezahlen(&w).unwrap();
    assert_eq!(bon.kosten, 0);
    let [(teil, menge, _, preis)] = &bon.lieferung[..] else {
        panic!("{:?}", bon.lieferung)
    };
    assert_eq!((teil.as_str(), *menge, *preis), ("waschmaschine", 2, 220));
    assert!(!l.gegangen("anna"), "a delivery list is no theft");
}

#[test]
fn full_pockets_are_noticed_at_the_shelf() {
    let mut l = laden(MARKT, "supermarkt");
    let (mut leben, a) = (Leben::neu(0), figur());
    let (i, at) = fach(&l, "brot");
    let p = inventar::Posten {
        id: "brot".into(),
        anzahl: 5,
    };
    inventar::erhalten(&mut leben, &[p]).unwrap();
    assert!(matches!(
        l.nehmen(&wer("anna", at, &leben, &a, 50), i),
        Err(Absage::Kauf(_))
    ));
    assert!(raum("gibt/es_nicht").is_none());
}
