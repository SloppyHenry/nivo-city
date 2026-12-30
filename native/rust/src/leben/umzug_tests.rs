use super::*;

use crate::leben::eigentum::{self, Eigentum};
use crate::leben::einrichtung::{self, standard_stand};

/// Without open rent.
fn umziehen(
    s: &mut BTreeMap<String, Akte>,
    w: &mut Wohnungen,
    haeuser: &[Haus],
    gebaeude: &[Gebaeude],
) -> Bericht {
    super::umziehen(s, w, haeuser, gebaeude, 0)
}

const TURM: &str = "hochhaeuser/mt_wohn@100,100";

fn haus(id: &str, plaetze: u32) -> Haus {
    let (_, x, z) = teile(id).unwrap();
    let raum = match gruppe(id) {
        "haeuser" => "innen/wohnen/loft",
        _ => "innen/wohnen/einzimmer",
    };
    Haus {
        id: id.into(),
        x,
        z,
        plaetze,
        raum: raum.into(),
    }
}

fn bau(id: &str, zaehlung: &[i64]) -> Gebaeude {
    let (_, x, z) = teile(id).unwrap();
    Gebaeude {
        id: id.into(),
        x,
        z,
        zaehlung: zaehlung.to_vec(),
    }
}

fn mieter_in(id: &str, seit: i64) -> Akte {
    let mut leben = Leben::neu(0);
    assert!(wohnen::zuteilen(
        &mut leben,
        &[haus(id, 9)],
        &[],
        (0.0, 0.0),
        seit
    ));
    Akte {
        leben,
        ort: String::new(),
    }
}

fn besitzer_von(adressen: &[&str]) -> Akte {
    let mut leben = Leben::neu(0);
    for a in adressen {
        let adr = wohnung::adresse(a).unwrap();
        leben.eigentum.push(Eigentum {
            adresse: a.to_string(),
            preis: wohnung::preis(&adr),
            seit: 5,
            stand: eigentum::VERMIETET.into(),
            mieter: "Mieter".into(),
            miete: wohnung::miete(&adr),
            abgerechnet: 7,
            bis: 0,
            runde: 2,
            wert: String::new(),
        });
    }
    Akte {
        leben,
        ort: String::new(),
    }
}

fn leute(l: &[(&str, Akte)]) -> BTreeMap<String, Akte> {
    l.iter()
        .map(|(id, a)| (id.to_string(), a.clone()))
        .collect()
}

fn heim(s: &BTreeMap<String, Akte>, id: &str) -> String {
    wohnen::haus_von(wohnen::wohnung(&s[id].leben).unwrap()).to_string()
}

/// A second run on the result changes nothing.
fn ruhig(s: &BTreeMap<String, Akte>, w: &Wohnungen, haeuser: &[Haus], gebaeude: &[Gebaeude]) {
    let (mut s2, mut w2) = (s.clone(), w.clone());
    // The game puts the players where the first run said.
    for a in s2.values_mut() {
        a.ort.clear();
    }
    let vorher = s2.clone();
    let b = umziehen(&mut s2, &mut w2, haeuser, gebaeude);
    assert_eq!(b, Bericht::default(), "second load");
    assert_eq!((&s2, &w2), (&vorher, w));
}

#[test]
fn a_shifted_house_stays_the_home_of_everybody_in_it() {
    let neu = "hochhaeuser/mt_wohn@101,99";
    let mut s = leute(&[("a", mieter_in(TURM, 1)), ("b", mieter_in(TURM, 2))]);
    s.get_mut("a").unwrap().ort = "wohnung:a".into();
    s.get_mut("b").unwrap().ort = "wohnung:a".into();
    let mut w = Wohnungen::default();
    w.eintraege
        .insert("a".into(), standard_stand("innen/wohnen/einzimmer"));
    let alt = w.clone();
    let hs = [haus("hochhaeuser/mt_schmal@100,101", 20), haus(neu, 20)];
    let b = umziehen(&mut s, &mut w, &hs, &[]);
    assert_eq!((heim(&s, "a"), heim(&s, "b")), (neu.into(), neu.into()));
    assert!(b.folgen["a"].verschoben && b.folgen["b"].verschoben);
    assert_eq!(b.folgen["a"].ort, neu, "at home: to the new door");
    assert_eq!(b.folgen["b"].ort, neu, "visitors too");
    assert_eq!(w, alt, "furnishing untouched");
    let i = wohnen::wohnung(&s["a"].leben).unwrap();
    assert_eq!((i.x, i.z, i.seit), (101.0, 99.0, 1));
    ruhig(&s, &w, &hs, &[]);
}

#[test]
fn a_house_next_door_that_was_there_before_is_not_the_shifted_one() {
    let nachbar = "hochhaeuser/mt_wohn@110,100";
    let versetzt = "hochhaeuser/mt_wohn@120,100";
    let mut s = leute(&[("a", mieter_in(TURM, 1)), ("n", mieter_in(nachbar, 1))]);
    let hs = [haus(nachbar, 20), haus(versetzt, 20)];
    umziehen(&mut s, &mut Wohnungen::default(), &hs, &[]);
    assert_eq!(heim(&s, "a"), versetzt);
    assert_eq!(heim(&s, "n"), nachbar);
}

#[test]
fn a_removed_house_gives_the_nearest_one_of_its_kind_with_room() {
    let voll = "hochhaeuser/mt_schmal@110,100";
    let frei = "hochhaeuser/mt_kasten@160,100";
    let villa = "haeuser/villa@105,100";
    let mut s = leute(&[
        ("a", mieter_in(TURM, 3)),
        ("b", mieter_in(TURM, 1)),
        ("v", mieter_in(voll, 1)),
    ]);
    let hs = [haus(voll, 2), haus(frei, 20), haus(villa, 2)];
    let b = umziehen(&mut s, &mut Wohnungen::default(), &hs, &[]);
    assert_eq!(heim(&s, "b"), voll, "first in, first choice");
    assert_eq!(
        heim(&s, "a"),
        frei,
        "full house skipped, villa is another kind"
    );
    assert!(!b.folgen["a"].verschoben && !b.folgen.contains_key("v"));
    ruhig(&s, &Wohnungen::default(), &hs, &[]);
}

#[test]
fn without_a_free_house_the_home_is_kept_and_the_player_stands_outside() {
    let voll = "hochhaeuser/mt_schmal@110,100";
    let mut a = mieter_in(TURM, 1);
    a.ort = "wohnung:a".into();
    let mut s = leute(&[("a", a), ("v", mieter_in(voll, 1))]);
    let b = umziehen(&mut s, &mut Wohnungen::default(), &[haus(voll, 1)], &[]);
    assert_eq!(heim(&s, "a"), TURM, "never deleted");
    assert_eq!(b.folgen["a"].ort, STRASSE);
    assert!(b.log[0].starts_with("FEHLER a"));
    // A later map with room solves it.
    let hs = [haus(voll, 1), haus("hochhaeuser/schlank@900,0", 3)];
    umziehen(&mut s, &mut Wohnungen::default(), &hs, &[]);
    assert_eq!(heim(&s, "a"), "hochhaeuser/schlank@900,0");
}

#[test]
fn a_home_in_another_kind_of_house_is_furnished_again() {
    let mut s = leute(&[("a", mieter_in("haeuser/villa@0,0", 1))]);
    let mut w = Wohnungen::default();
    w.eintraege
        .insert("a".into(), standard_stand("innen/wohnen/loft"));
    let n = w.eintraege["a"].moebel.len();
    let hs = [haus(TURM, 20)];
    umziehen(&mut s, &mut w, &hs, &[]);
    let st = &w.eintraege["a"];
    assert_eq!(st.typ, "innen/wohnen/einzimmer");
    let lager: i64 = w
        .lager
        .get("a")
        .into_iter()
        .flatten()
        .map(|p| p.anzahl)
        .sum();
    assert_eq!(st.moebel.len() + lager as usize, n, "nothing lost");
    ruhig(&s, &w, &hs, &[]);
}

#[test]
fn bought_flats_keep_floor_tenant_price_and_rent() {
    let alt = format!("{TURM}#4.3");
    let mut s = leute(&[("a", besitzer_von(&[&alt]))]);
    let mut w = Wohnungen::default();
    let key = wohnung_raum::schluessel("a", &alt);
    w.eintraege
        .insert(key.clone(), standard_stand(&wohnung_raum::typ_von(&alt)));
    let vorher = s["a"].leben.eigentum[0].clone();
    let bs = [bau("hochhaeuser/mt_wohn@102,100", &[0, 4, 4, 4, 4, 4])];
    let b = umziehen(&mut s, &mut w, &[], &bs);
    let e = s["a"].leben.eigentum[0].clone();
    assert_eq!(e.adresse, "hochhaeuser/mt_wohn@102,100#4.3");
    assert_eq!(e.wert, alt);
    let gleich = Eigentum {
        adresse: vorher.adresse.clone(),
        wert: String::new(),
        ..e.clone()
    };
    assert_eq!(gleich, vorher, "only the address changed");
    assert_eq!(b.folgen["a"].gekauft, 1);
    let neu = wohnung_raum::schluessel("a", &e.adresse);
    assert!(w.eintraege.contains_key(&neu) && !w.eintraege.contains_key(&key));
    ruhig(&s, &w, &[], &bs);
    // Price and rent survive saving, and the sale pays the old price.
    let mut l = crate::leben::lesen::lesen(&json!(s["a"].leben), 9);
    assert_eq!(l.eigentum[0], e);
    let erloes = eigentum::verkaufen(&mut l, &e.adresse, 0).unwrap();
    assert_eq!(erloes, vorher.preis * eigentum::VERKAUF_PROZENT / 100);
}

/// A house of the same kind in the quarter goes before a nearer one of another kind: floor, door
/// and furniture stay as they are. Two vanished houses never become the same new one.
#[test]
fn a_flat_stays_in_its_kind_of_house_within_the_quarter() {
    let mut s = leute(&[
        ("a", besitzer_von(&["hochhaeuser/podium@0,0#3.2"])),
        ("b", besitzer_von(&["hochhaeuser/podium@40,0#3.2"])),
        ("c", besitzer_von(&["hochhaeuser/podium@900,0#3.2"])),
    ]);
    let heute = [
        bau("hochhaeuser/mt_loft@5,0", &[0, 3, 3, 3]),
        bau("hochhaeuser/podium@150,0", &[0, 3, 3, 3]),
        bau("hochhaeuser/podium@-120,0", &[0, 3, 3, 3]),
        bau("hochhaeuser/mt_loft@905,0", &[0, 3, 3, 3]),
    ];
    let mut w = Wohnungen::default();
    umziehen(&mut s, &mut w, &[], &heute);
    let ort = |id: &str| s[id].leben.eigentum[0].adresse.clone();
    assert_eq!(ort("a"), "hochhaeuser/podium@-120,0#3.2");
    assert_eq!(ort("b"), "hochhaeuser/podium@150,0#3.2");
    assert_eq!(ort("c"), "hochhaeuser/mt_loft@905,0#3.2", "too far away");
}

/// Apartments share a tower of their kind; the owner next to it keeps the paired one.
#[test]
fn a_flat_goes_to_its_kind_of_house_even_if_others_moved_in() {
    let mut s = leute(&[
        ("a", besitzer_von(&["hochhaeuser/podium@0,0#3.2"])),
        ("b", besitzer_von(&["hochhaeuser/podium@60,0#3.2"])),
    ]);
    let heute = [
        bau("hochhaeuser/mt_loft@0,0", &[0, 3, 3, 3]),
        bau("hochhaeuser/podium@80,0", &[0, 3, 3, 3]),
    ];
    let mut w = Wohnungen::default();
    umziehen(&mut s, &mut w, &[], &heute);
    let mut orte: Vec<String> = ["a", "b"]
        .iter()
        .map(|id| s[*id].leben.eigentum[0].adresse.clone())
        .collect();
    orte.sort();
    assert!(
        orte.iter()
            .all(|o| o.starts_with("hochhaeuser/podium@80,0#3."))
    );
    assert_ne!(orte[0], orte[1], "each its own door");
}

#[test]
fn a_rebuilt_house_with_the_same_id_moves_only_flats_that_are_gone() {
    let (bleibt, oben) = (format!("{TURM}#2.1"), format!("{TURM}#9.1"));
    let mut s = leute(&[
        ("a", besitzer_von(&[&bleibt, &oben])),
        ("b", besitzer_von(&[&format!("{TURM}#5.1")])),
    ]);
    let bs = [bau(TURM, &[0, 2, 2, 2, 2, 2])];
    let b = umziehen(&mut s, &mut Wohnungen::default(), &[], &bs);
    let adr = |i: usize| s["a"].leben.eigentum[i].adresse.clone();
    assert_eq!(adr(0), bleibt);
    assert_eq!(adr(1), format!("{TURM}#5.2"), "next free one below");
    assert!(!b.folgen.contains_key("b"));
}

#[test]
fn whole_houses_go_to_whole_houses() {
    let alt = "altstadt/haus_erker@0,0#0.5";
    let mut s = leute(&[
        ("a", besitzer_von(&[alt])),
        ("b", besitzer_von(&["altstadt/haus_hoch@20,0#0.6"])),
    ]);
    let bs = [
        bau("altstadt/haus_hoch@20,0", &[-6]),
        bau("hochhaeuser/mt_wohn@5,0", &[0, 4]),
        bau("altstadt/haus_schmal@60,0", &[-4]),
    ];
    umziehen(&mut s, &mut Wohnungen::default(), &[], &bs);
    let e = &s["a"].leben.eigentum[0];
    assert_eq!(e.adresse, "altstadt/haus_schmal@60,0#0.4");
    assert_eq!(e.wert, alt);
}

#[test]
fn a_full_target_house_and_an_old_furnishing_are_skipped() {
    let ziel = "hochhaeuser/mt_schmal@110,100";
    let mut s = leute(&[
        ("a", besitzer_von(&[&format!("{TURM}#1.1")])),
        ("b", besitzer_von(&[&format!("{ziel}#1.1")])),
    ]);
    let mut w = Wohnungen::default();
    let alt = format!("a|{ziel}#1.2");
    let stand = standard_stand(&wohnung_raum::typ_von(&format!("{ziel}#1.2")));
    w.eintraege.insert(alt.clone(), stand);
    let fern = "hochhaeuser/mt_schmal@400,100";
    let bs = [bau(ziel, &[0, 2]), bau(fern, &[0, 1])];
    umziehen(&mut s, &mut w, &[], &bs);
    assert_eq!(s["a"].leben.eigentum[0].adresse, format!("{fern}#1.1"));
    assert!(w.eintraege.contains_key(&alt));
    // Nothing free at all: the entry stays.
    let mut s = leute(&[("a", besitzer_von(&[&format!("{TURM}#1.1")]))]);
    let b = umziehen(
        &mut s,
        &mut w,
        &[],
        &[bau("altstadt/haus_hoch@20,0", &[-6])],
    );
    assert_eq!(s["a"].leben.eigentum[0].adresse, format!("{TURM}#1.1"));
    assert!(b.log[0].starts_with("FEHLER"));
}

#[test]
fn players_in_a_building_that_is_gone_stand_on_the_street() {
    let mut a = mieter_in(TURM, 1);
    a.ort = "hochhaeuser/mt_schmal@7,7".into();
    let mut b = mieter_in(TURM, 1);
    b.ort = TURM.into();
    let mut c = mieter_in(TURM, 1);
    c.ort = "schiffe/dampfer@7,7".into();
    let mut s = leute(&[("a", a), ("b", b), ("c", c)]);
    let r = umziehen(
        &mut s,
        &mut Wohnungen::default(),
        &[haus(TURM, 20)],
        &[bau(TURM, &[])],
    );
    assert_eq!(r.folgen["a"].ort, STRASSE);
    assert!(!r.folgen.contains_key("b"));
    assert!(!r.folgen.contains_key("c"), "not a building of the list");
}

#[test]
fn an_old_save_with_float_numbers_goes_through_the_json_call() {
    let v = json!({
        "spieler": {
            "alt": {"leben": {}, "ort": ""},
            "a": {"leben": {
                "immobilien": [{"id": format!("wohnung@{TURM}"), "typ": "wohnung", "x": 100.0, "z": 100.0, "seit": 1.0}],
                "eigentum": [{"adresse": format!("{TURM}#1.1"), "stand": "selbst", "seit": 3.0}],
            }, "ort": "wohnung:a"},
        },
        "wohnungen": {"eintraege": {"a": json!(einrichtung::standard_stand("innen/wohnen/einzimmer"))}},
        "haeuser": [{"id": "hochhaeuser/mt_wohn@103,100", "x": 103.0, "z": 100.0, "plaetze": 20.0, "raum": "innen/wohnen/einzimmer"}],
        "gebaeude": [{"haus": "hochhaeuser/mt_wohn@102,100", "x": 102.0, "z": 100.0, "zaehlung": [0.0, 2.0]}],
    });
    let out = aus_json(&v, 50);
    let a = &out["spieler"]["a"];
    assert_eq!(a["heim"], "hochhaeuser/mt_wohn@103,100");
    assert_eq!((&a["ort"], &a["gekauft"]), (&a["heim"], &json!(1)));
    let e = &a["leben"]["eigentum"][0];
    assert_eq!(e["adresse"], "hochhaeuser/mt_wohn@102,100#1.1");
    assert!(out["spieler"].get("alt").is_none(), "nothing to move");
    assert_eq!(out["wohnungen"], json!(einrichtung::lesen(&v["wohnungen"])));
}

#[test]
fn no_houses_known_changes_nothing() {
    let mut a = besitzer_von(&[&format!("{TURM}#1.1")]);
    a.ort = "wohnung:a".into();
    let mut s = leute(&[("a", a)]);
    let b = umziehen(&mut s, &mut Wohnungen::default(), &[], &[]);
    assert_eq!(b, Bericht::default());
}

/// Hotels hold no apartments any more, but the house still stands.
#[test]
fn homes_in_a_hotel_move_out_and_keep_everything() {
    let hotel = "hochhaeuser/hotel_neon@0,0";
    let alt = format!("{hotel}#4.2");
    let mut anna = mieter_in(hotel, 1);
    anna.leben.eigentum = besitzer_von(&[&alt]).leben.eigentum;
    let vorher = anna.leben.eigentum[0].clone();
    let mut s = leute(&[("anna", anna)]);
    let mut w = Wohnungen::default();
    let schluessel = wohnung_raum::schluessel("anna", &alt);
    w.eintraege
        .insert(schluessel.clone(), standard_stand("innen/wohnen/einzimmer"));
    // The server does not list hotels among the homes; the building has no count (or an old one).
    let haeuser = [haus(TURM, 9)];
    let gebaeude = [bau(hotel, &[]), bau(TURM, &[0, 4, 4, 4, 4])];
    let b = umziehen(&mut s, &mut w, &haeuser, &gebaeude);
    assert_eq!(heim(&s, "anna"), TURM);
    assert_eq!(b.folgen["anna"].gekauft, 1);
    let e = &s["anna"].leben.eigentum[0];
    assert_eq!(e.adresse, format!("{TURM}#4.2"));
    assert_eq!(
        (e.preis, e.miete, &e.mieter, &e.stand),
        (vorher.preis, vorher.miete, &vorher.mieter, &vorher.stand)
    );
    assert!(!w.eintraege.contains_key(&schluessel));
    assert!(
        w.eintraege
            .contains_key(&wohnung_raum::schluessel("anna", &e.adresse))
    );
    ruhig(&s, &w, &haeuser, &gebaeude);
}

/// Without another free apartment on the map nothing is lost.
#[test]
fn a_flat_in_a_hotel_stays_when_the_map_has_no_other() {
    let hotel = "hochhaeuser/hotel_neon@0,0";
    let alt = format!("{hotel}#4.2");
    let mut s = leute(&[("anna", besitzer_von(&[&alt]))]);
    let gebaeude = [bau(hotel, &[0, 5, 5, 5, 5])];
    let b = umziehen(&mut s, &mut Wohnungen::default(), &[], &gebaeude);
    assert_eq!(s["anna"].leben.eigentum[0].adresse, alt);
    assert!(b.log[0].starts_with("FEHLER"));
}

/// A shop that stands as a home now (or the other way round) is still the same house: the flat
/// upstairs stays where it is, even beside others of its model.
#[test]
fn a_flat_stays_when_its_house_changes_between_shop_and_home() {
    let mut s = leute(&[("a", besitzer_von(&["altstadt/haus_erker@0,0#2.1"]))]);
    let heute = [
        bau("altstadt/haus_mansard@1,0", &[0, 1, 1, 1]),
        bau("altstadt/haus_erker_wohnen@0,0", &[2, 1, 1, 1]),
        bau("altstadt/haus_erker@30,0", &[0, 1, 1, 1]),
    ];
    let mut w = Wohnungen::default();
    umziehen(&mut s, &mut w, &[], &heute);
    let da = &s["a"].leben.eigentum[0].adresse;
    assert_eq!(da, "altstadt/haus_erker_wohnen@0,0#2.1");
}
