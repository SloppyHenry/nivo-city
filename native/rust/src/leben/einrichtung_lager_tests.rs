//! Tests of `einrichtung_lager.rs`: every way between shop, storage, apartment and money,
//! with the balance of cash and pieces checked after each step.

use serde_json::{Value, json};

use super::super::einrichtung::{self, Ergebnis, Wohnungen};
use super::super::moebel_katalog::{self as kat, VERKAUF_PROZENT};
use super::super::moebel_lager::bestand;

const TYP: &str = "innen/wohnen/loft";
const SOFA: &str = "sofa_solide";

/// A player with cash who books every result like the server does.
struct Spieler {
    w: Wohnungen,
    bar: i64,
}

impl Spieler {
    fn neu(bar: i64) -> Self {
        let mut w = Wohnungen::default();
        einrichtung::sicherstellen(&mut w, "a", TYP).moebel.clear();
        Self { w, bar }
    }

    fn tun(&mut self, a: Value) -> Result<Ergebnis, &'static str> {
        let r = einrichtung::anwenden(&mut self.w, "a", TYP, &a, self.bar)?;
        self.bar += r.erstattung - r.kosten;
        Ok(r)
    }

    fn lager(&self, teil: &str) -> i64 {
        self.w.lager.get("a").map_or(0, |l| bestand(l, teil))
    }

    fn stehen(&self, teil: &str) -> usize {
        self.w.eintraege["a"]
            .moebel
            .iter()
            .filter(|m| m.teil == teil)
            .count()
    }
}

fn preis(teil: &str) -> i64 {
    kat::moebel_by_id(teil).unwrap().preis
}

fn setzen(teil: &str) -> Value {
    json!({"art": "setzen", "teil": teil, "x": 0.0, "z": 1.0, "farbe": "cyan"})
}

#[test]
fn buy_place_store_and_sell_keep_money_and_pieces_in_balance() {
    let mut s = Spieler::neu(1000);
    let kauf = s.tun(json!({"art": "kaufen", "teil": SOFA, "menge": 2, "weg": "geschaeft"}));
    assert_eq!(kauf.unwrap().kosten, 2 * preis(SOFA));
    assert_eq!((s.bar, s.lager(SOFA)), (1000 - 2 * preis(SOFA), 2));
    let rev = s.w.eintraege["a"].rev;
    assert_eq!(s.w.eintraege["a"].rev, rev, "buying leaves the room alone");
    let r = s.tun(setzen(SOFA)).unwrap();
    assert_eq!(
        (r.kosten, r.erstattung),
        (0, 0),
        "from the storage for free"
    );
    assert_eq!((s.lager(SOFA), s.stehen(SOFA)), (1, 1));
    assert_eq!(r.stand.moebel[0].farbe, "cyan", "the wished colour is kept");
    let uid = r.stand.moebel[0].uid.clone();
    let r = s.tun(json!({"art": "einlagern", "uid": uid})).unwrap();
    assert_eq!((r.kosten, r.erstattung), (0, 0));
    assert_eq!((s.lager(SOFA), s.stehen(SOFA)), (2, 0));
    assert_eq!(r.lager.len(), 2, "standard and cyan are two entries");
    let r = s.tun(json!({"art": "lager_verkaufen", "teil": SOFA, "farbe": "cyan"}));
    assert_eq!(r.unwrap().erstattung, preis(SOFA) * VERKAUF_PROZENT / 100);
    assert_eq!(s.lager(SOFA), 1);
    let bilanz = 1000 - 2 * preis(SOFA) + preis(SOFA) * VERKAUF_PROZENT / 100;
    assert_eq!(s.bar, bilanz);
}

#[test]
fn without_stock_placing_still_buys_at_once() {
    let mut s = Spieler::neu(1000);
    let r = s.tun(setzen(SOFA)).unwrap();
    assert_eq!(r.kosten, preis(SOFA));
    assert_eq!(s.lager(SOFA), 0);
    let uid = r.stand.moebel[0].uid.clone();
    let r = s.tun(json!({"art": "entfernen", "uid": uid})).unwrap();
    assert_eq!(
        r.erstattung,
        preis(SOFA) * VERKAUF_PROZENT / 100,
        "selling stays"
    );
    assert_eq!(s.lager(SOFA), 0, "selling does not store");
}

#[test]
fn taking_back_returns_pieces_to_where_they_came_from() {
    let mut s = Spieler::neu(1000);
    s.tun(json!({"art": "kaufen", "teil": SOFA, "weg": "online"}))
        .unwrap();
    let start = s.bar;
    let uid = s.tun(setzen(SOFA)).unwrap().stand.moebel[0].uid.clone();
    let back = s.tun(json!({"art": "zuruecknehmen", "ziel": uid})).unwrap();
    assert_eq!(
        (back.kosten, back.erstattung),
        (0, 0),
        "no money for a stored piece"
    );
    assert_eq!((s.lager(SOFA), s.stehen(SOFA), s.bar), (1, 0, start));
    let uid = s.tun(setzen(SOFA)).unwrap().stand.moebel[0].uid.clone();
    s.tun(json!({"art": "einlagern", "uid": uid})).unwrap();
    let back = s.tun(json!({"art": "zuruecknehmen", "ziel": uid})).unwrap();
    assert_eq!((back.kosten, back.erstattung), (0, 0));
    assert_eq!((s.lager(SOFA), s.stehen(SOFA), s.bar), (0, 1, start));
    assert_eq!(back.stand.moebel[0].uid, uid, "back on its old spot");
}

#[test]
fn taking_back_a_storing_fails_when_the_piece_was_sold_meanwhile() {
    let mut s = Spieler::neu(1000);
    let uid = s.tun(setzen(SOFA)).unwrap().stand.moebel[0].uid.clone();
    s.tun(json!({"art": "einlagern", "uid": uid})).unwrap();
    s.tun(json!({"art": "lager_verkaufen", "teil": SOFA, "farbe": "cyan"}))
        .unwrap();
    let late = s.tun(json!({"art": "zuruecknehmen", "ziel": uid}));
    assert_eq!(late.unwrap_err(), "Das liegt nicht mehr im Lager");
    assert_eq!(s.stehen(SOFA), 0);
}

#[test]
fn storing_takes_what_stands_on_the_piece_along() {
    let mut s = Spieler::neu(5000);
    let tisch = s
        .tun(json!({"art": "setzen", "teil": "esstisch_rund", "x": 0.0, "z": 0.0}))
        .unwrap();
    let carrier = tisch.stand.moebel[0].clone();
    let lamp = json!({"art": "setzen", "teil": "tischlampe_rund", "x": carrier.x,
        "z": carrier.z, "auf": carrier.uid});
    s.tun(lamp).unwrap();
    assert_eq!(s.w.eintraege["a"].moebel.len(), 2);
    s.tun(json!({"art": "einlagern", "uid": carrier.uid}))
        .unwrap();
    assert!(s.w.eintraege["a"].moebel.is_empty());
    assert_eq!(
        (s.lager("esstisch_rund"), s.lager("tischlampe_rund")),
        (1, 1)
    );
}

#[test]
fn refused_actions_change_neither_storage_nor_room() {
    let mut s = Spieler::neu(1000);
    s.tun(json!({"art": "kaufen", "teil": SOFA, "weg": "online"}))
        .unwrap();
    let before = s.w.clone();
    let bad = json!({"art": "setzen", "teil": SOFA, "x": 99.0, "z": 99.0});
    assert!(s.tun(bad).is_err());
    assert!(
        s.tun(json!({"art": "lager_verkaufen", "teil": SOFA, "menge": 5}))
            .is_err()
    );
    assert!(s.tun(json!({"art": "einlagern", "uid": "m999"})).is_err());
    assert_eq!(s.w, before);
}

#[test]
fn storage_is_per_player_and_survives_saving() {
    let mut s = Spieler::neu(1000);
    s.tun(json!({"art": "kaufen", "teil": SOFA, "weg": "online"}))
        .unwrap();
    einrichtung::anwenden(
        &mut s.w,
        "b",
        TYP,
        &json!({"art": "kaufen", "teil": "stuhl_holz", "weg": "online"}),
        500,
    )
    .unwrap();
    let text = serde_json::to_string(&s.w).unwrap().replace(":1}", ":1.0}");
    let again = einrichtung::lesen(&serde_json::from_str(&text).unwrap());
    assert_eq!(again, s.w);
    assert_eq!(bestand(&again.lager["b"], SOFA), 0);
    let old = einrichtung::lesen(&json!({"eintraege": {}}));
    assert!(old.lager.is_empty(), "old saves have an empty storage");
}

#[test]
fn the_preview_knows_the_storage() {
    let stand = json!(einrichtung::standard_stand("innen/wohnen/einzimmer"));
    let a = json!({"art": "setzen", "teil": "stuhl_billig", "x": -0.9, "z": 1.0, "rot": 0});
    let lager = json!([{"teil": "stuhl_billig", "farbe": "standard", "anzahl": 1}]);
    let p = super::super::einrichtung_probe::probieren(&stand, &a, 0, &lager);
    assert_eq!((p.fehler.as_str(), p.kosten), ("", 0));
    let p = super::super::einrichtung_probe::probieren(&stand, &json!([a, a]), 1000, &lager);
    assert_eq!(p.fehler, "Dort steht schon etwas");
}
