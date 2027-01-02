use super::tuerschloss::*;
use crate::interior::wohnung::{self, Adresse};

const JETZT: i64 = 1_800_000_000;

/// A whole house whose NPC owner sells, or lives in it and does not.
fn haus(verkauf: bool) -> Adresse {
    (0..200)
        .filter_map(|x| wohnung::adresse(&format!("altstadt/haus_schmal@{x},5#0.5")))
        .find(|a| wohnung::eigner(a).zu_verkaufen() == verkauf)
        .expect("both kinds stand in the city")
}

fn frage(a: &Adresse) -> Frage {
    Frage {
        haus: a.haus.clone(),
        zaehlung: vec![-a.nr],
        spieler: "ich".into(),
        jetzt: JETZT,
        ..Frage::default()
    }
}

fn verkauft(f: &mut Frage, a: &Adresse, besitzer: &str, stand: &str, darf: bool) {
    let v = Verkauft {
        besitzer_id: besitzer.into(),
        stand: stand.into(),
        darf,
    };
    f.verkauft.insert(a.text(), v);
}

fn warum(t: &Tueren, a: &Adresse, f: &Frage) -> Grund {
    let u = urteil(t, a, f);
    assert_eq!(u.offen, u.grund != Grund::Verschlossen);
    u.grund
}

#[test]
fn strangers_stand_outside_unless_it_is_for_sale() {
    let t = Tueren::new();
    let (zu, offen) = (haus(false), haus(true));
    assert_eq!(warum(&t, &zu, &frage(&zu)), Grund::Verschlossen);
    assert_eq!(warum(&t, &offen, &frage(&offen)), Grund::Besichtigen);
    assert_eq!(verschlossen(&t, &frage(&zu)).zu, [zu.text()]);
    assert!(verschlossen(&t, &frage(&offen)).zu.is_empty());
}

#[test]
fn own_doors_are_open_until_a_tenant_lives_there() {
    let (t, a) = (Tueren::new(), haus(false));
    for (stand, soll) in [
        ("selbst", Grund::Eigen),
        ("leer", Grund::Eigen),
        ("vermietet", Grund::Verschlossen),
        ("kuendigung", Grund::Verschlossen),
    ] {
        let mut f = frage(&a);
        // Owners always have the right to visit themselves.
        verkauft(&mut f, &a, "ich", stand, true);
        assert_eq!(warum(&t, &a, &f), soll, "{stand}");
    }
    let mut f = frage(&a);
    f.heim = a.haus.clone();
    assert_eq!(warum(&t, &a, &f), Grund::Eigen, "the home they live in");
    f.heim = "altstadt/haus_schmal@900,900".into();
    assert_eq!(warum(&t, &a, &f), Grund::Verschlossen);
}

#[test]
fn homes_of_other_players_open_for_their_visitors_only() {
    let (t, a) = (Tueren::new(), haus(true));
    for (stand, darf, soll) in [
        ("selbst", false, Grund::Verschlossen),
        ("selbst", true, Grund::Eingelassen),
        ("leer", true, Grund::Eingelassen),
        ("vermietet", true, Grund::Verschlossen),
        ("kuendigung", true, Grund::Verschlossen),
    ] {
        let mut f = frage(&a);
        verkauft(&mut f, &a, "anna", stand, darf);
        assert_eq!(warum(&t, &a, &f), soll, "{stand} {darf}");
    }
}

#[test]
fn a_resident_lets_one_visitor_in_for_a_while() {
    let (mut t, a) = (Tueren::new(), haus(false));
    assert!(oeffnen(&mut t, &a.text(), "ich", JETZT, JETZT + 60));
    assert!(oeffnen(&mut t, &a.text(), "ich", JETZT, JETZT + 10));
    let mut f = frage(&a);
    let u = urteil(&t, &a, &f);
    assert_eq!((u.grund, u.bis), (Grund::Eingelassen, JETZT + 60));
    assert_eq!(verschlossen(&t, &f).bis, JETZT + 60);
    f.spieler = "anna".into();
    assert_eq!(warum(&t, &a, &f), Grund::Verschlossen, "not for others");
    f.spieler = "ich".into();
    f.jetzt = JETZT + 60;
    assert_eq!(warum(&t, &a, &f), Grund::Verschlossen, "the time is over");
}

#[test]
fn a_broken_lock_is_open_for_everybody_and_never_makes_an_owner() {
    let (mut t, a) = (Tueren::new(), haus(true));
    let mut f = frage(&a);
    verkauft(&mut f, &a, "anna", "selbst", false);
    assert!(oeffnen(&mut t, &a.text(), "", JETZT, JETZT + 60));
    for spieler in ["ich", "ben"] {
        f.spieler = spieler.into();
        assert_eq!(warum(&t, &a, &f), Grund::Aufgebrochen);
    }
    aufraeumen(&mut t, JETZT + 60);
    assert!(t.is_empty(), "repaired");
}

#[test]
fn only_doors_that_exist_open() {
    let mut t = Tueren::new();
    assert!(!oeffnen(
        &mut t,
        "altstadt/haus_schmal",
        "ich",
        JETZT,
        JETZT + 9
    ));
    let a = haus(false);
    assert!(!oeffnen(&mut t, &a.text(), "ich", JETZT, JETZT));
    for i in 0..40 {
        oeffnen(&mut t, &a.text(), &format!("p{i}"), JETZT, JETZT + 9);
    }
    assert_eq!(t[&a.text()].einlass.len(), 32);
}

#[test]
fn every_flat_of_a_tower_has_its_own_lock() {
    let f = Frage {
        haus: "hochhaeuser/wohnturm@10,20".into(),
        zaehlung: vec![0, 8, 8, 8],
        spieler: "ich".into(),
        jetzt: JETZT,
        ..Frage::default()
    };
    let zu = verschlossen(&Tueren::new(), &f).zu;
    assert!(!zu.is_empty() && zu.len() < 24, "{zu:?}");
    let a = wohnung::adresse(&zu[0]).unwrap();
    assert!(!wohnung::eigner(&a).zu_verkaufen());
}

#[test]
fn stored_doors_survive_floats_and_damage() {
    let (mut t, a) = (Tueren::new(), haus(false));
    oeffnen(&mut t, &a.text(), "ich", JETZT, JETZT + 60);
    oeffnen(&mut t, &a.text(), "", JETZT, JETZT + 90);
    let text = serde_json::json!(t).to_string();
    let mit_komma = text.replace(&(JETZT + 60).to_string(), &format!("{}.0", JETZT + 60));
    assert_ne!(text, mit_komma);
    assert_eq!(lesen(&serde_json::from_str(&mit_komma).unwrap()), t);
    let kaputt = serde_json::json!({a.text(): {"einlass": {"ich": "bald"}, "kaputt_bis": []}});
    assert_eq!(lesen(&kaputt)[&a.text()], Tuer::default());
    assert!(lesen(&serde_json::json!([1])).is_empty());
}
