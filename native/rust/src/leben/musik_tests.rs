use super::*;

fn t(id: &str, s: i64) -> Titel {
    Titel {
        id: id.into(),
        titel: id.to_uppercase(),
        kuenstler: "K".into(),
        dauer_ms: s * 1000,
        datei: format!("x/{id}.mp3"),
        lizenz: "CC0".into(),
        quelle: "q".into(),
    }
}

fn kat() -> Katalog {
    Katalog {
        version: 1,
        basis_url: "https://m.example/".into(),
        sender: vec![
            Sender {
                id: "a".into(),
                name: "A FM".into(),
                genre: "Lofi".into(),
                beschreibung: String::new(),
                farbe: "#ffaa00".into(),
                titel: vec!["a1".into(), "a2".into(), "a3".into()],
            },
            Sender {
                id: "b".into(),
                name: "B".into(),
                genre: "Jazz".into(),
                beschreibung: String::new(),
                farbe: "#00aaff".into(),
                titel: vec!["b1".into()],
            },
        ],
        titel: vec![t("a1", 100), t("a2", 200), t("a3", 300), t("b1", 50)],
    }
}

const T0: i64 = RADIO_EPOCHE_MS + 1_000_000_000;

fn musik(k: &Katalog) -> Musik {
    let mut m = lesen(&json!({"sender": "a"}), k);
    fortschreiben(&mut m, k, T0);
    m
}

#[test]
fn radio_ist_fuer_alle_gleich_und_laeuft_weiter() {
    let k = kat();
    let s = k.sender("a").unwrap();
    let (t1, p1) = live(s, &k, T0).unwrap();
    assert_eq!(live(s, &k, T0), Some((t1.clone(), p1)));
    // 1 s later the same track, 1 s further (unless it just ended).
    let (t2, p2) = live(s, &k, T0 + 1000).unwrap();
    if t1 == t2 {
        assert_eq!(p2, p1 + 1000);
    }
    // A round lasts 600 s and holds every track once.
    let mut gesehen = std::collections::BTreeSet::new();
    let mut zeit = T0 - p1;
    for _ in 0..3 {
        let (id, pos) = live(s, &k, zeit).unwrap();
        assert_eq!(pos, 0);
        gesehen.insert(id.clone());
        zeit += k.dauer(&id);
    }
    assert!(gesehen.len() >= 2);
}

#[test]
fn liste_springt_weiter_und_zurueck() {
    let k = kat();
    let mut m = musik(&k);
    aendern(
        &mut m,
        &k,
        &json!({"aktion": "sender", "sender": "a", "modus": "liste"}),
        T0,
    )
    .unwrap();
    assert_eq!(m.titel, "a1");
    aendern(&mut m, &k, &json!({"aktion": "weiter"}), T0).unwrap();
    assert_eq!(m.titel, "a2");
    // Back within 3 s goes to the previous track, later it restarts the track.
    aendern(&mut m, &k, &json!({"aktion": "zurueck"}), T0 + 1000).unwrap();
    assert_eq!(m.titel, "a1");
    aendern(&mut m, &k, &json!({"aktion": "zurueck"}), T0 + 10_000).unwrap();
    assert_eq!((m.titel.as_str(), m.pos_ms), ("a1", 0));
}

#[test]
fn liste_schreibt_ueber_mehrere_titel_fort() {
    let k = kat();
    let mut m = musik(&k);
    aendern(
        &mut m,
        &k,
        &json!({"aktion": "titel", "titel": "a1", "sender": "a"}),
        T0,
    )
    .unwrap();
    // 100 s a1 + 200 s a2 + 5 s into a3.
    assert!(fortschreiben(&mut m, &k, T0 + 305_000));
    assert_eq!(m.titel, "a3");
    assert_eq!(position(&m, T0 + 305_000), 5000);
    // Wraps around to a1.
    fortschreiben(&mut m, &k, T0 + 610_000);
    assert_eq!(m.titel, "a1");
    assert_eq!(position(&m, T0 + 610_000), 10_000);
}

#[test]
fn pause_haelt_die_position() {
    let k = kat();
    let mut m = musik(&k);
    aendern(&mut m, &k, &json!({"aktion": "titel", "titel": "a2"}), T0).unwrap();
    aendern(&mut m, &k, &json!({"aktion": "pause"}), T0 + 20_000).unwrap();
    assert!(!fortschreiben(&mut m, &k, T0 + 900_000));
    assert_eq!(position(&m, T0 + 900_000), 20_000);
    aendern(
        &mut m,
        &k,
        &json!({"aktion": "springen", "pos_ms": 999_999}),
        T0,
    )
    .unwrap();
    assert_eq!(m.pos_ms, 199_500);
}

#[test]
fn radio_verbietet_springen_und_weiter() {
    let k = kat();
    let mut m = musik(&k);
    assert_eq!(
        aendern(&mut m, &k, &json!({"aktion": "weiter"}), T0),
        Err(FEHLER_RADIO)
    );
    assert_eq!(
        aendern(&mut m, &k, &json!({"aktion": "springen", "pos_ms": 0}), T0),
        Err(FEHLER_RADIO)
    );
}

#[test]
fn favoriten_und_ungueltiges() {
    let k = kat();
    let mut m = musik(&k);
    let alt = m.clone();
    assert!(
        aendern(
            &mut m,
            &k,
            &json!({"aktion": "favorit", "titel": "zz", "an": true}),
            T0
        )
        .is_err()
    );
    assert!(
        aendern(
            &mut m,
            &k,
            &json!({"aktion": "lautstaerke", "wert": 101}),
            T0
        )
        .is_err()
    );
    assert!(
        aendern(
            &mut m,
            &k,
            &json!({"aktion": "ausgabe", "ausgabe": "tv"}),
            T0
        )
        .is_err()
    );
    assert_eq!(m, alt);
    aendern(
        &mut m,
        &k,
        &json!({"aktion": "favorit", "titel": "b1", "an": true}),
        T0,
    )
    .unwrap();
    aendern(
        &mut m,
        &k,
        &json!({"aktion": "sender", "sender": FAVORITEN, "modus": "liste"}),
        T0,
    )
    .unwrap();
    assert_eq!(m.titel, "b1");
    // Favourites are no radio station.
    assert!(
        aendern(
            &mut m,
            &k,
            &json!({"aktion": "sender", "sender": FAVORITEN, "modus": "radio"}),
            T0
        )
        .is_err()
    );
}

#[test]
fn lesen_ist_nachsichtig_und_ansicht_hat_url() {
    let k = kat();
    let m = lesen(
        &json!({"modus": "x", "sender": "weg", "titel": "weg", "lautstaerke": 500,
                "favoriten": ["a1", "weg", "a1"], "ausgabe": "?"}),
        &k,
    );
    assert_eq!(m.modus, "radio");
    assert_eq!(m.lautstaerke, 100);
    assert_eq!(m.favoriten, vec!["a1".to_string()]);
    assert_eq!(m.ausgabe, "pc");
    let mut m = m;
    fortschreiben(&mut m, &k, T0);
    let v = ansicht(&m, &k, T0, "");
    assert!(
        v["url"]
            .as_str()
            .unwrap()
            .starts_with("https://m.example/x/")
    );
    assert_eq!(v["sender_name"], "A FM");
    assert!(v["rest_ms"].as_i64().unwrap() > 0);
}

#[test]
fn zufall_mischt_reproduzierbar() {
    let mut a: Vec<String> = (0..20).map(|i| i.to_string()).collect();
    let mut b = a.clone();
    mischen(&mut a, 7);
    mischen(&mut b, 7);
    assert_eq!(a, b);
    let mut c = a.clone();
    mischen(&mut c, 8);
    assert_ne!(a, c);
}

#[test]
fn katalog_im_repo_ist_lesbar() {
    let k = &*KATALOG;
    assert!(!k.sender.is_empty());
    for s in &k.sender {
        assert!(s.titel.iter().all(|t| k.titel(t).is_some()), "{}", s.id);
        assert!(live(s, k, T0).is_some(), "{}", s.id);
    }
}

#[test]
fn ganze_zahlen_aus_godot() {
    let mut v = json!({"pos_ms": 5.0, "x": [2.0, 2.5], "lautstaerke": 70.0});
    ganzzahlen(&mut v);
    assert_eq!(v, json!({"pos_ms": 5, "x": [2, 2.5], "lautstaerke": 70}));
    let m = lesen(&v, &kat());
    assert_eq!(m.lautstaerke, 70);
}

#[test]
fn auto_oder_kopfhoerer() {
    let k = kat();
    let mut m = musik(&k);
    // On foot without headphones: silent; in the car: radio.
    assert!(!hoerbar(&m, ""));
    assert!(hoerbar(&m, FAHRZEUG) && hoerbar(&m, WOHNUNG));
    // The PC changing the station does not put headphones on.
    aendern(&mut m, &k, &json!({"aktion": "sender", "sender": "b"}), T0).unwrap();
    assert!(!m.kopfhoerer);
    // Starting on the phone does, pausing there takes them off.
    aendern(
        &mut m,
        &k,
        &json!({"aktion": "spielen", "vom_handy": true}),
        T0,
    )
    .unwrap();
    assert!(m.kopfhoerer && hoerbar(&m, ""));
    aendern(
        &mut m,
        &k,
        &json!({"aktion": "pause", "vom_handy": true}),
        T0,
    )
    .unwrap();
    assert!(!m.kopfhoerer && !hoerbar(&m, FAHRZEUG));
    // Handed to the phone: the PC stays quiet even in the car.
    aendern(&mut m, &k, &json!({"aktion": "spielen"}), T0).unwrap();
    aendern(
        &mut m,
        &k,
        &json!({"aktion": "ausgabe", "ausgabe": "handy"}),
        T0,
    )
    .unwrap();
    assert!(!hoerbar(&m, FAHRZEUG));
}

#[test]
fn oeffentliche_gebaeude_haben_passende_musik() {
    assert_eq!(ort_sender("altstadt/haus_bar@10,20"), Some("blaue_stunde"));
    assert_eq!(
        ort_sender("altstadt/haus_baecker@0,0"),
        Some("nachtschicht")
    );
    assert_eq!(
        ort_sender("innen/justiz/polizeiwache@0,0"),
        Some("klavierbar")
    );
    assert_eq!(ort_sender("altstadt/eckhaus_90@0,0"), None);
    assert_eq!(ort_sender("hochhaeuser/mt_kasten@0,0"), None, "flats above");
    assert_eq!(ort_sender("kulturmeile/jazzclub@0,0"), Some("blaue_stunde"));
    assert_eq!(
        ort_sender("bahnhofsviertel/hotel_luna@0,0"),
        Some("klavierbar")
    );
    assert_eq!(ort_sender("wohnung:k1"), None);
    assert_eq!(ort_sender("kraftwerk/kw_kontrolle@0,0"), None);
    assert_eq!(ort_sender("wachen/bld_klinik@0,0"), Some("klavierbar"));
}

#[test]
fn every_pub_and_club_has_a_station_that_exists() {
    let k = &*KATALOG;
    for m in crate::sim::nightlife::models() {
        let id = ort_sender(&format!("{m}@1,2")).unwrap();
        assert!(k.sender(id).is_some(), "{m}: {id}");
    }
    assert_eq!(ort_sender("nachtleben/techno_club@1,2"), Some("untergrund"));
}

#[test]
fn sender_blaettern() {
    let k = kat();
    assert_eq!(nachbar_sender(&k, "a", 1).unwrap().id, "b");
    assert_eq!(nachbar_sender(&k, "b", 1).unwrap().id, "a");
    assert_eq!(nachbar_sender(&k, "a", -1).unwrap().id, "b");
    assert_eq!(nachbar_sender(&k, "a", 5).unwrap().id, "b");
}

#[test]
fn a_room_radio_plays_its_station_for_everyone() {
    let k = kat();
    let m = musik(&k);
    let v = ansicht(&m, &k, T0, &format!("{RADIO}b"));
    assert_eq!(v["hintergrund"]["sender"], "b");
    assert_eq!(
        v["hoerbar"], false,
        "the room radio wins over the own music"
    );
}

#[test]
fn headphones_show_only_while_listening_on_foot() {
    let k = kat();
    let mut m = musik(&k);
    assert!(!traegt_kopfhoerer(&m, ""), "the silent default radio");
    let phone = |m: &mut Musik, a: Value| {
        let mut a = a;
        a["vom_handy"] = json!(true);
        aendern(m, &k, &a, T0).unwrap();
    };
    phone(&mut m, json!({"aktion": "spielen"}));
    let shown = |m: &Musik, ort: &str| ansicht(m, &k, T0, ort)["traegt_kopfhoerer"] == true;
    assert!(shown(&m, "") && shown(&m, "altstadt/haus_bar@10,20"));
    // Loudspeakers: car, own apartment, a room radio.
    assert!(!shown(&m, FAHRZEUG) && !shown(&m, WOHNUNG) && !shown(&m, "radio:b"));
    // Paused on the PC (keeps the wish for headphones): off all the same.
    aendern(&mut m, &k, &json!({"aktion": "pause"}), T0).unwrap();
    assert!(m.kopfhoerer && !shown(&m, ""));
}

#[test]
fn music_playing_on_the_phone_is_heard_with_headphones() {
    let k = kat();
    let mut m = musik(&k);
    let a = json!({"aktion": "ausgabe", "ausgabe": "handy", "vom_handy": true});
    aendern(&mut m, &k, &a, T0).unwrap();
    assert!(traegt_kopfhoerer(&m, ""));
    // Back to the PC on foot: goes on in the headphones instead of falling silent.
    let a = json!({"aktion": "ausgabe", "ausgabe": "pc", "vom_handy": true});
    aendern(&mut m, &k, &a, T0).unwrap();
    assert!(hoerbar(&m, "") && traegt_kopfhoerer(&m, ""));
}
