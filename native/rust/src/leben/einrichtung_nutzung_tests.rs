use super::*;
use crate::leben::einrichtung::{self, Wohnungen};
use serde_json::json;

const TYP: &str = "innen/wohnen/loft";

fn mit(teile: &[&str]) -> (Wohnungen, Vec<String>) {
    let mut w = Wohnungen::default();
    let st = einrichtung::sicherstellen(&mut w, "a", TYP);
    st.moebel.clear();
    st.waende.clear();
    let mut uids = Vec::new();
    for (i, t) in teile.iter().enumerate() {
        let x = -2.0 + i as f64 * 1.6;
        let a = json!({"art": "setzen", "teil": t, "x": x, "z": 1.5});
        let res = einrichtung::anwenden(&mut w, "a", TYP, &a, 100_000).expect(t);
        uids.push(res.stand.moebel.last().expect("piece").uid.clone());
    }
    (w, uids)
}

fn stand(w: &mut Wohnungen) -> &mut WohnungStand {
    w.eintraege.get_mut("a").expect("home")
}

#[test]
fn catalog_pieces_get_their_use() {
    let n = |id: &str| nutzung(kat::moebel_by_id(id).expect(id));
    assert_eq!(n("sofa_3sitzer_grau"), SITZEN);
    assert_eq!(n("stuhl_holz"), SITZEN);
    assert_eq!(n("bett_doppel"), SCHLAFEN);
    assert_eq!(n("kuehlschrank"), KUEHLSCHRANK);
    assert_eq!(n("bad_spiegel_rund"), SPIEGEL);
    assert_eq!(n("fernseher_wand_luxus"), FERNSEHER);
    assert_eq!(n("plattenspieler_neon"), RADIO);
    assert_eq!(n("stehlampe_bogen"), LAMPE);
    assert_eq!(n("herd_freistehend"), HERD);
    assert_eq!(n("kueche_unterschrank_ofen"), HERD);
    assert_eq!(n("kuehlschrank_mini"), KUEHLSCHRANK);
    for id in [
        "kinositz_reihe_3",
        "luxussitz_paar",
        "paerchensitz",
        "nacht_sitznische_gruen",
        "nacht_liegestuhl_petrol",
        "nacht_biergarnitur",
    ] {
        assert_eq!(n(id), SITZEN, "{id}");
    }
    assert_eq!(n("liegesitz_paar"), SCHLAFEN);
    assert_eq!(n("nacht_musikbox"), RADIO);
    assert_eq!(n("wandleuchte_spiegel"), LAMPE);
    assert_eq!(n("esstisch_rund"), "");
    assert_eq!(n("tv_board_klein"), "");
    assert!(tabelle()["bett_einzel"] == SCHLAFEN);
}

#[test]
fn one_seat_per_player_and_one_player_per_seat() {
    let (mut w, u) = mit(&["sessel_blau", "sessel_grau"]);
    let st = stand(&mut w);
    let rev = st.rev;
    assert_eq!(nutzen(st, &u[0], "p1", 0), Ok(Wirkung::Sitzen));
    assert!(st.rev > rev);
    assert_eq!(nutzen(st, &u[0], "p2", 0), Err("Da ist schon jemand"));
    assert_eq!(nutzen(st, &u[1], "p1", 0), Ok(Wirkung::Sitzen));
    assert_eq!(st.belegt.len(), 1, "moved over");
    assert_eq!(nutzen(st, &u[1], "p1", 0), Ok(Wirkung::Aufstehen));
    assert_eq!(nutzen(st, &u[0], "p2", 0), Ok(Wirkung::Sitzen));
    assert!(verlassen(st, "p2"));
    assert!(st.belegt.is_empty());
}

#[test]
fn lamps_switch_and_switch_off_when_stored() {
    let (mut w, u) = mit(&["stehlampe_bogen"]);
    let st = stand(&mut w);
    assert_eq!(
        nutzen(st, &u[0], "p1", 0),
        Ok(Wirkung::Schalter { an: true })
    );
    assert_eq!(st.an, vec![u[0].clone()]);
    let a = json!({"art": "einlagern", "uid": u[0]});
    let res = einrichtung::anwenden(&mut w, "a", TYP, &a, 0).expect("stored");
    assert!(res.stand.an.is_empty());
}

#[test]
fn stove_switches_on_and_off() {
    let (mut w, u) = mit(&["herd_freistehend"]);
    let st = stand(&mut w);
    assert_eq!(
        nutzen(st, &u[0], "anna", 0),
        Ok(Wirkung::Schalter { an: true })
    );
    assert!(st.an.contains(&u[0]));
    assert_eq!(
        nutzen(st, &u[0], "anna", 0),
        Ok(Wirkung::Schalter { an: false })
    );
}

#[test]
fn fridge_gives_a_snack_then_pauses() {
    let (mut w, u) = mit(&["kuehlschrank"]);
    let st = stand(&mut w);
    let Ok(Wirkung::Snack(s)) = nutzen(st, &u[0], "p1", 10) else {
        panic!("snack");
    };
    assert!(SNACKS.contains(&s.as_str()));
    assert!(nutzen(st, &u[0], "p1", 20).is_err());
    assert!(nutzen(st, &u[0], "p2", 20).is_ok(), "per player");
    assert!(nutzen(st, &u[0], "p1", 10 + SNACK_PAUSE).is_ok());
}

#[test]
fn sleepers_are_players_in_beds_and_state_survives_json() {
    let (mut w, u) = mit(&["bett_einzel", "sessel_blau"]);
    let st = stand(&mut w);
    assert_eq!(nutzen(st, &u[0], "p1", 0), Ok(Wirkung::Schlafen));
    assert_eq!(nutzen(st, &u[1], "p2", 0), Ok(Wirkung::Sitzen));
    assert_eq!(schlaefer(w.eintraege.values()), vec!["p1".to_string()]);
    let back = einrichtung::lesen(&json!(w));
    assert_eq!(back.eintraege["a"].belegt.len(), 2);
    assert_eq!(
        nutzen(stand(&mut w), "fehlt", "p1", 0),
        Err("Das Möbel gibt es nicht mehr")
    );
}

#[test]
fn a_radio_switched_on_plays_the_room_station() {
    let (mut w, u) = mit(&["plattenspieler_neon"]);
    let st = stand(&mut w);
    assert_eq!(laeuft(st), None);
    nutzen(st, &u[0], "p1", 0).expect("on");
    assert_eq!(laeuft(st), Some(START_SENDER));
    sender_waehlen(st, "blaue_stunde").expect("station");
    assert_eq!(laeuft(st), Some("blaue_stunde"));
    assert!(sender_waehlen(st, "kaputt!").is_err());
    let back = einrichtung::lesen(&json!(w));
    assert_eq!(back.eintraege["a"].sender, "blaue_stunde");
}
