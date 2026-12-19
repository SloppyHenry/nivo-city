use super::*;
use crate::leben::einrichtung::{self as e, Wohnungen};
use serde_json::json;

const TYP: &str = "innen/wohnen/loft";

fn mit_lampen() -> (Wohnungen, Vec<String>) {
    let mut w = Wohnungen::default();
    let st = e::sicherstellen(&mut w, "a", TYP);
    st.moebel.clear();
    st.waende.clear();
    let mut uids = Vec::new();
    for (i, t) in ["stehlampe_bogen", "stehlampe_bogen", "wand_neonschild_herz"]
        .iter()
        .enumerate()
    {
        let a = json!({"art": "setzen", "teil": t, "x": -2.0 + i as f64 * 1.5, "z": 1.0, "ort": "auto"});
        let r = e::anwenden(&mut w, "a", TYP, &a, 99_999).expect(t);
        uids.push(r.stand.moebel.last().unwrap().uid.clone());
    }
    (w, uids)
}

fn tun(w: &mut Wohnungen, a: Value) -> Result<e::Ergebnis, &'static str> {
    e::anwenden(w, "a", TYP, &a, 0)
}

#[test]
fn lamps_get_colour_and_brightness_and_signs_a_checked_text() {
    let (mut w, u) = mit_lampen();
    let r = tun(
        &mut w,
        json!({"art": "licht", "uid": u[0], "farbe": "pink", "hell": 500}),
    )
    .unwrap();
    assert_eq!(
        r.stand.licht[&u[0]],
        Licht {
            farbe: "pink".into(),
            hell: HELL_MAX
        }
    );
    assert!(
        tun(
            &mut w,
            json!({"art": "licht", "uid": u[2], "farbe": "pink"})
        )
        .is_err()
    );
    assert!(tun(&mut w, json!({"art": "licht", "uid": u[0], "farbe": "rot"})).is_err());
    let r = tun(
        &mut w,
        json!({"art": "schild", "uid": u[2], "text": "  Nivo  Bar! ", "farbe": "cyan"}),
    )
    .unwrap();
    assert_eq!(r.stand.schilder[&u[2]].text, "Nivo Bar!");
    assert!(
        tun(
            &mut w,
            json!({"art": "schild", "uid": u[2], "text": "viel zu langer schildtext"})
        )
        .is_err()
    );
    assert!(
        tun(
            &mut w,
            json!({"art": "schild", "uid": u[2], "text": "Fuck"})
        )
        .is_err()
    );
    assert!(text_pruefen("Wichser!").is_err() && text_pruefen("Ich ♥ Dich").is_ok());
    let back = e::lesen(&json!(w));
    assert_eq!(back.eintraege["a"].schilder[&u[2]].farbe, "cyan");
}

#[test]
fn scenes_switch_lamps_and_own_ones_are_kept() {
    let (mut w, u) = mit_lampen();
    let st = w.eintraege.get_mut("a").unwrap();
    szene(st, "party").unwrap();
    assert_eq!(st.an.len(), 2, "only the lamps");
    assert_ne!(st.licht[&u[0]].farbe, st.licht[&u[1]].farbe);
    szene(st, "aus").unwrap();
    assert!(st.an.is_empty());
    st.an.push(u[1].clone());
    szene_speichern(st, &json!({"name": "Lesen"})).unwrap();
    szene(st, "aus").unwrap();
    szene(st, "lesen").unwrap();
    assert_eq!(st.an, vec![u[1].clone()]);
    assert!(szene(st, "gibtsnicht").is_err());
    assert!(szene_speichern(st, &json!({"name": "Party"})).is_err());
}
