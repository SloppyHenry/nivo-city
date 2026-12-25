use super::*;

#[test]
fn werk_ist_gueltig_und_kostenlos() {
    let w = Bauplan::werk();
    assert_eq!(pruefen(&w), Ok(()));
    assert_eq!(kosten(&w, &w), 0);
    let f = fahrwerte(&w);
    assert!((f.beschleunigung - 1.0).abs() < 1e-9);
    assert!((f.verbrauch - 1.0).abs() < 1e-9);
    assert!((f.rad - 1.0).abs() < 1e-9);
}

#[test]
fn kennzeichen_ist_kostenlos() {
    let w = Bauplan::werk();
    let n = Bauplan {
        kennzeichen: "NC HR 42".into(),
        ..w.clone()
    };
    assert_eq!(pruefen(&n), Ok(()));
    assert_eq!(kosten(&w, &n), 0);
}

#[test]
fn falsche_werte_werden_abgelehnt() {
    let w = Bauplan::werk();
    assert_eq!(
        pruefen(&Bauplan {
            motor: 9,
            ..w.clone()
        }),
        Err(Ungueltig::Wert)
    );
    assert_eq!(
        pruefen(&Bauplan {
            lack: "rot".into(),
            ..w.clone()
        }),
        Err(Ungueltig::Farbe)
    );
    assert_eq!(
        pruefen(&Bauplan {
            kennzeichen: "zu lang 123".into(),
            ..w.clone()
        }),
        Err(Ungueltig::Kennzeichen)
    );
    assert_eq!(
        pruefen(&Bauplan {
            spoiler: "nc_felge_stahl".into(),
            ..w.clone()
        }),
        Err(Ungueltig::Teil)
    );
    assert_eq!(
        pruefen(&Bauplan {
            hoehe: 0,
            ..w.clone()
        }),
        Err(Ungueltig::ZuTiefOhneGewinde)
    );
    assert_eq!(
        pruefen(&Bauplan {
            hoehe: 0,
            fahrwerk: 2,
            ..w
        }),
        Ok(())
    );
}

#[test]
fn preise_summieren_sich() {
    let w = Bauplan::werk();
    let n = Bauplan {
        lack: "#e23b4f".into(),
        spoiler: "part_spoiler_gt_cyan".into(),
        zoll: 3,
        motor: 1,
        ..w.clone()
    };
    assert_eq!(
        kosten(&w, &n),
        LACK_PREIS + 2400 + 2 * FELGE_PRO_ZOLL + MOTOR[1]
    );
    // Going back to factory parts costs only the steps that are priced by distance.
    assert_eq!(kosten(&n, &w), LACK_PREIS + 2 * FELGE_PRO_ZOLL);
}

#[test]
fn die_neuen_lacke_stehen_hinten() {
    let w = Bauplan::werk();
    for (finish, preis) in [(1, 300), (2, 900), (3, 1_600), (4, 700), (5, 3_200)] {
        let n = Bauplan {
            finish,
            lack: "#1e90a7".into(),
            ..w.clone()
        };
        assert_eq!(pruefen(&n), Ok(()), "any colour goes with finish {finish}");
        assert_eq!(kosten(&w, &n), LACK_PREIS + preis);
    }
    let fremd = Bauplan { finish: 6, ..w };
    assert_eq!(pruefen(&fremd), Err(Ungueltig::Wert));
}

#[test]
fn felgen_haben_ausfuehrung_zweitfarbe_und_grenze() {
    let w = Bauplan::werk();
    let n = Bauplan {
        felge: "nc_felge_mesh".into(),
        felge_art: 4,
        felge_farbe: "#c4c5c8".into(),
        felge_farbe2: "#111116".into(),
        ..w.clone()
    };
    assert_eq!(pruefen(&n), Ok(()));
    assert_eq!(kosten(&w, &n), 2_100 + 900 + 2 * FARBE_PREIS);
    let fremd = Bauplan {
        felge_art: 5,
        ..w.clone()
    };
    assert_eq!(pruefen(&fremd), Err(Ungueltig::Wert));
    let mut grenzen = Vec::new();
    for (typ, _) in tuning_garage::AUTOS {
        let most = tuning_garage::zoll_max(typ);
        assert!(
            (21..=24).contains(&most),
            "old plans up to 21 inches stay valid: {typ}"
        );
        grenzen.push(most);
        for (zoll, inches) in FELGE_ZOLL.iter().enumerate() {
            let p = Bauplan {
                modell: typ.into(),
                zoll,
                ..w.clone()
            };
            assert_eq!(pruefen(&p).is_ok(), *inches <= most, "{typ} {inches}");
        }
    }
    assert!(grenzen.iter().any(|g| *g > 21));
}

#[test]
fn benannte_teile_sind_vollstaendig() {
    let teile = crate::leben::tuning_teile::teile();
    assert!(teile.len() >= 23);
    for t in teile {
        assert!(
            t.preis > 0 && !t.name_de.is_empty() && !t.name_en.is_empty(),
            "{}",
            t.id
        );
    }
}

#[test]
fn anlagen_nur_in_autos_mit_platz() {
    let mit = |modell: &str, stufe: usize| Bauplan {
        modell: modell.into(),
        kofferraum: format!("nc_koffer_anlage_{stufe}"),
        ..Bauplan::werk()
    };
    assert_eq!(pruefen(&mit("car_minivan", 3)), Ok(()));
    assert_eq!(pruefen(&mit("", 2)), Ok(()), "the first car");
    assert_eq!(pruefen(&mit("", 3)), Err(Ungueltig::Teil));
    assert_eq!(pruefen(&mit("car_offroad_4x4", 1)), Ok(()));
    assert_eq!(pruefen(&mit("car_offroad_4x4", 2)), Err(Ungueltig::Teil));
    assert_eq!(kosten(&Bauplan::werk(), &mit("", 2)), 3_600);
}

#[test]
fn mehr_motor_zieht_staerker_und_verbraucht_mehr() {
    let w = Bauplan::werk();
    let stark = fahrwerte(&Bauplan {
        motor: 3,
        ..w.clone()
    });
    assert!(stark.beschleunigung > 2.0);
    assert!(stark.verbrauch > 1.5);
    let akku = fahrwerte(&Bauplan { akku: 3, ..w });
    assert!(akku.akku > 1.9);
    assert!(akku.beschleunigung < 1.0);
}

#[test]
fn tiefer_lenkt_besser() {
    let w = Bauplan::werk();
    let tief = fahrwerte(&Bauplan {
        hoehe: 0,
        fahrwerk: 2,
        ..w.clone()
    });
    assert!(tief.lenkung > fahrwerte(&w).lenkung);
    assert!(tief.hoehe_m < 0.0);
}

#[test]
fn json_ohne_felder_ist_werk_aehnlich() {
    let p: Bauplan = serde_json::from_str("{\"zoll\":1,\"hoehe\":4}").unwrap();
    assert_eq!(p, Bauplan::werk());
}

#[test]
fn fehlende_felder_sind_werk() {
    let plan: Bauplan = serde_json::from_str(r#"{"motor":3}"#).unwrap();
    assert_eq!(plan.zoll, 1);
    assert_eq!(plan.hoehe, 4);
}

#[test]
fn neue_teile_passen_nur_in_ihr_feld() {
    let w = Bauplan::werk();
    let n = Bauplan {
        haube: "nc_haube_carbon".into(),
        kotfluegel: "nc_kotfluegel_widebody".into(),
        ruecklicht: "nc_rueck_band".into(),
        kofferraum: "part_nos_bottles".into(),
        dachhutze: "nc_dachhutze_box".into(),
        ..w.clone()
    };
    assert_eq!(pruefen(&n), Ok(()));
    assert_eq!(kosten(&w, &n), 2_300 + 1_900 + 800 + 2_600 + 1_100);
    let falsch = Bauplan {
        haube: "nc_rueck_band".into(),
        ..w.clone()
    };
    assert_eq!(pruefen(&falsch), Err(Ungueltig::Teil));
    let fremd = Bauplan {
        modell: "emg_police_patrol".into(),
        ..w
    };
    assert_eq!(pruefen(&fremd), Err(Ungueltig::Modell));
}
