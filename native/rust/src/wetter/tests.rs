use super::verlauf::{BLOCK, STUNDE, decken, moment};
use super::*;

fn anteil(e: &Einstellung, f: impl Fn(Lage) -> bool) -> f64 {
    let n = 4000;
    let hits = (0..n)
        .filter(|k| f(moment(f64::from(*k) * BLOCK + BLOCK * 0.5, e).0))
        .count();
    hits as f64 / f64::from(n)
}

#[test]
fn deterministic() {
    let e = Einstellung::default();
    assert_eq!(moment(12345.0, &e), moment(12345.0, &e));
}

#[test]
fn preset_has_varied_weather() {
    let e = Einstellung::default();
    let schlecht = anteil(&e, Lage::ist_schlecht);
    assert!(schlecht > 0.2 && schlecht < 0.6, "bad share {schlecht}");
    assert!(anteil(&e, |l| l == Lage::Schnee) > 0.03);
}

#[test]
fn no_snow_outside_winter() {
    let e = Einstellung {
        jahreszeit: Jahreszeit::Sommer,
        ..Default::default()
    };
    assert_eq!(anteil(&e, Lage::nur_winter), 0.0);
    assert!(anteil(&e, |l| l == Lage::Gewitter) > 0.02);
}

#[test]
fn frequency_zero_means_fair_weather_only() {
    let e = Einstellung {
        haeufigkeit: 0.0,
        ..Default::default()
    };
    assert_eq!(anteil(&e, Lage::ist_schlecht), 0.0);
}

#[test]
fn disallowed_never_happens() {
    let mut erlaubt = [true; 10];
    erlaubt[Lage::Schneesturm.index()] = false;
    let e = Einstellung {
        erlaubt,
        ..Default::default()
    };
    assert_eq!(anteil(&e, |l| l == Lage::Schneesturm), 0.0);
}

#[test]
fn nothing_allowed_is_clear() {
    let e = Einstellung {
        erlaubt: [false; 10],
        ..Default::default()
    };
    assert_eq!(anteil(&e, |l| l == Lage::Klar), 1.0);
}

#[test]
fn manual_wins_and_ends() {
    let e = Einstellung {
        haeufigkeit: 0.0,
        manuell: Some(Manuell {
            lage: Lage::Gewitter,
            ab: 1000.0,
            bis: 2000.0,
        }),
        ..Default::default()
    };
    assert_eq!(moment(1500.0, &e).0, Lage::Gewitter);
    assert!(moment(1500.0, &e).1.blitze > 0.99);
    assert!(moment(2200.0, &e).1.blitze < 0.01);
}

#[test]
fn values_change_smoothly() {
    let e = Einstellung {
        haeufigkeit: 2.0,
        ..Default::default()
    };
    let mut last = moment(0.0, &e).1;
    for i in 1..20_000 {
        let w = moment(f64::from(i), &e).1;
        for (a, b) in [
            (last.regen, w.regen),
            (last.wolken, w.wolken),
            (last.schnee, w.schnee),
        ] {
            assert!((a - b).abs() < 0.08, "jump at {i}");
        }
        last = w;
    }
}

#[test]
fn snow_cover_builds_and_melts() {
    let mut erlaubt = [false; 10];
    erlaubt[Lage::Klar.index()] = true;
    let e = Einstellung {
        erlaubt,
        manuell: Some(Manuell {
            lage: Lage::Schnee,
            ab: 0.0,
            bis: 6.0 * STUNDE,
        }),
        ..Default::default()
    };
    let voll = decken(6.0 * STUNDE, &e).1;
    let spaeter = decken(14.0 * STUNDE, &e).1;
    assert!(voll > 0.8, "cover {voll}");
    assert!(spaeter < voll && spaeter > 0.0);
}
