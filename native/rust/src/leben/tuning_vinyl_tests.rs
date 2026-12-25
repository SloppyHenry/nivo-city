use super::*;
use crate::leben::tuning::{Ungueltig, kosten as umbau, pruefen};

fn lage(motiv: &str, farben: &[&str]) -> Lage {
    Lage {
        motiv: motiv.into(),
        farben: farben.iter().map(|f| (*f).to_string()).collect(),
    }
}

fn mit(lagen: Vec<Lage>) -> Bauplan {
    Bauplan {
        lagen,
        ..Bauplan::werk()
    }
}

#[test]
fn every_motif_is_complete_and_unique() {
    let k = katalog();
    let gruppen: Vec<&str> = k["gruppen"]
        .as_array()
        .unwrap()
        .iter()
        .map(|g| g["id"].as_str().unwrap())
        .collect();
    let motive = k["motive"].as_array().unwrap();
    assert!(motive.len() >= 82 + 10 + 5);
    let mut ids: Vec<&str> = Vec::new();
    for m in motive {
        let id = m["id"].as_str().unwrap();
        assert!(!ids.contains(&id), "{id} twice");
        ids.push(id);
        assert!(m["preis"].as_i64().unwrap() > 0, "price of {id}");
        assert!(!m["name_de"].as_str().unwrap().is_empty());
        assert!(!m["name_en"].as_str().unwrap().is_empty());
        let gruppe = m["gruppe"].as_str().unwrap();
        assert!(gruppen.contains(&gruppe) || ["schrift", "klassiker"].contains(&gruppe));
        let farben = m["farben"].as_array().unwrap();
        assert!((1..=FARBEN_MAX).contains(&farben.len()), "colours of {id}");
        assert!(farben.iter().all(|f| farbe_ok(f.as_str().unwrap())));
        assert_eq!(pruefen(&mit(vec![lage(id, &[])])), Ok(()));
    }
}

#[test]
fn only_known_motifs_and_three_layers() {
    let drei = vec![lage("drache", &["#ff0000"]); 3];
    assert_eq!(pruefen(&mit(drei.clone())), Ok(()));
    let mut vier = drei;
    vier.push(lage("tiger", &[]));
    assert_eq!(pruefen(&mit(vier)), Err(Ungueltig::Vinyl));
    for id in [
        "", "ufo", "zahl_", "zahl_100", "zahl_007", "zahl_-1", "zahl_+7",
    ] {
        assert_eq!(
            pruefen(&mit(vec![lage(id, &[])])),
            Err(Ungueltig::Vinyl),
            "{id}"
        );
    }
    assert_eq!(pruefen(&mit(vec![lage("zahl_7", &[])])), Ok(()));
    let bunt = mit(vec![lage("tiger", &["#ff0000"; 4])]);
    assert_eq!(pruefen(&bunt), Err(Ungueltig::Vinyl));
    assert_eq!(
        pruefen(&mit(vec![lage("tiger", &["rot"])])),
        Err(Ungueltig::Vinyl)
    );
}

#[test]
fn the_one_vinyl_of_an_old_plan_becomes_the_first_layer() {
    let alt: Bauplan = serde_json::from_str(r##"{"vinyl":3,"vinyl_farbe":"#ff2fd0"}"##).unwrap();
    let neu = umgezogen(alt);
    assert_eq!(neu.lagen, vec![lage("flammen", &["#ff2fd0"])]);
    assert_eq!(umgezogen(neu.clone()), neu, "only once");
    assert_eq!(pruefen(&neu), Ok(()));
    let text = serde_json::to_string(&neu).unwrap();
    assert!(!text.contains("vinyl"), "the old fields are gone");
    let ohne: Bauplan = serde_json::from_str(r#"{"vinyl":1}"#).unwrap();
    assert_eq!(umgezogen(ohne).lagen, vec![lage("rallye", &[])]);
    let falsch: Bauplan = serde_json::from_str(r#"{"vinyl":9}"#).unwrap();
    assert_eq!(pruefen(&umgezogen(falsch)), Err(Ungueltig::Wert));
}

#[test]
fn layers_are_paid_once() {
    let w = Bauplan::werk();
    let eins = mit(vec![lage("drache", &[])]);
    assert_eq!(umbau(&w, &eins), 1_800);
    let zwei = mit(vec![lage("rauten", &["#112233"]), lage("drache", &[])]);
    assert_eq!(umbau(&eins, &zwei), 550, "the dragon only moved up");
    let bunt = mit(vec![lage("drache", &["#112233"])]);
    assert_eq!(umbau(&zwei, &bunt), FARBE_PREIS);
    assert_eq!(umbau(&zwei, &w), 0, "taking vinyls off is free");
    assert_eq!(umbau(&eins, &mit(vec![lage("drache", &[]); 2])), 1_800);
}

#[test]
fn a_plan_with_three_layers_stays_small() {
    let voll = mit(vec![lage("streifen_tricolor", &["#ff0000"; 3]); 3]);
    assert!(serde_json::to_string(&voll.lagen).unwrap().len() < 300);
}
