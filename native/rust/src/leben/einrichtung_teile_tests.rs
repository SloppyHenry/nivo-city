use super::*;
use crate::leben::einrichtung::{self, Wohnungen};
use serde_json::json;

const TYP: &str = "innen/wohnen/loft";

fn mit(teile: &[&str]) -> (WohnungStand, Vec<String>) {
    let mut w = Wohnungen::default();
    let st = einrichtung::sicherstellen(&mut w, "a", TYP);
    st.moebel.clear();
    st.waende.clear();
    let mut uids = Vec::new();
    for (i, t) in teile.iter().enumerate() {
        let a = json!({"art": "setzen", "teil": t, "x": -3.5 + i as f64 * 2.2, "z": 1.5});
        let res = einrichtung::anwenden(&mut w, "a", TYP, &a, 100_000).expect(t);
        uids.push(res.stand.moebel.last().expect("piece").uid.clone());
    }
    (w.eintraege.remove("a").expect("home"), uids)
}

#[test]
fn every_control_belongs_to_a_catalog_piece() {
    for (teil, liste) in griffe() {
        assert!(kat::moebel_by_id(teil).is_some(), "{teil}");
        let mut ids: Vec<&str> = liste.iter().map(|g| g.id.as_str()).collect();
        ids.sort_unstable();
        ids.dedup();
        assert_eq!(ids.len(), liste.len(), "{teil}: twice");
    }
}

#[test]
fn doors_open_and_plates_glow_one_by_one() {
    let (mut st, u) = mit(&["kuehlschrank", "herd_luxus"]);
    assert_eq!(bedienen(&mut st, &u[0], "tuer_kuehl"), Ok("auf"));
    assert!(ist_an(&st, &u[0], "tuer_kuehl"));
    assert!(!ist_an(&st, &u[0], "tuer_gefrier"));
    assert_eq!(bedienen(&mut st, &u[0], "tuer_kuehl"), Ok("zu"));
    assert!(st.teile.is_empty(), "as the model stands: nothing stored");
    assert_eq!(bedienen(&mut st, &u[1], "platte_2"), Ok("an"));
    assert_eq!(st.teile[&u[1]], ["platte_2"]);
    assert!(bedienen(&mut st, &u[1], "tuer_kuehl").is_err());
    assert!(bedienen(&mut st, "m999", "platte_2").is_err());
}

#[test]
fn a_fire_that_burns_goes_out_first() {
    let (mut st, u) = mit(&["kamin"]);
    assert!(ist_an(&st, &u[0], "geraet"));
    assert_eq!(bedienen(&mut st, &u[0], "geraet"), Ok("aus"));
    assert_eq!(bedienen(&mut st, &u[0], "geraet"), Ok("an"));
}

#[test]
fn the_switch_at_the_door_takes_all_lamps() {
    let (mut st, u) = mit(&[
        "stehlampe_bogen",
        "stehlampe_konisch",
        "plattenspieler_neon",
    ]);
    nutzung::nutzen(&mut st, &u[0], "p", 0).expect("lamp");
    nutzung::nutzen(&mut st, &u[2], "p", 0).expect("record player");
    assert_eq!(bedienen(&mut st, EINGANG, ""), Ok("licht_aus"));
    assert_eq!(st.an, [u[2].clone()], "music goes on");
    assert_eq!(st.dunkel, [0]);
    assert_eq!(bedienen(&mut st, EINGANG, ""), Ok("licht_an"));
    assert!(st.an.contains(&u[0]) && st.an.contains(&u[1]));
    assert!(st.dunkel.is_empty());
}

#[test]
fn the_shower_runs_while_someone_stands_in_it() {
    let (mut st, u) = mit(&["dusche_kabine", "badewanne", "sessel_blau"]);
    assert_eq!(
        nutzung::nutzen(&mut st, &u[0], "p", 0),
        Ok(Wirkung::Duschen)
    );
    assert!(ist_an(&st, &u[0], WASSER));
    assert!(nutzung::nutzen(&mut st, &u[0], "q", 0).is_err());
    assert_eq!(nutzung::nutzen(&mut st, &u[1], "p", 0), Ok(Wirkung::Baden));
    assert!(!ist_an(&st, &u[0], WASSER), "left the shower");
    assert!(ist_an(&st, &u[1], WANNE));
    assert_eq!(
        nutzung::nutzen(&mut st, &u[1], "p", 0),
        Ok(Wirkung::Aufstehen)
    );
    assert_eq!(
        nutzung::nutzen(&mut st, &u[0], "p", 0),
        Ok(Wirkung::Duschen)
    );
    assert!(nutzung::verlassen(&mut st, "p"));
    assert!(!ist_an(&st, &u[0], WASSER));
}

#[test]
fn stored_controls_survive_and_nonsense_goes() {
    let (mut st, u) = mit(&["kuehlschrank"]);
    bedienen(&mut st, &u[0], "tuer_kuehl").expect("door");
    st.dunkel.push(3);
    let v = serde_json::to_value(&st).expect("json");
    assert_eq!(lesen(v.get("teile")), st.teile);
    assert_eq!(lesen_dunkel(v.get("dunkel")), [3]);
    let mut raw = lesen(Some(
        &json!({u[0].clone(): ["tuer_kuehl", "quatsch"], "m99": ["x"]}),
    ));
    std::mem::swap(&mut st.teile, &mut raw);
    aufraeumen(&mut st);
    assert_eq!(st.teile[&u[0]], ["tuer_kuehl"]);
    assert_eq!(st.teile.len(), 1);
}
