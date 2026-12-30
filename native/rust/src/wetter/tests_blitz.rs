use super::blitz::*;
use super::*;

fn gewitter() -> Einstellung {
    Einstellung {
        manuell: Some(Manuell {
            lage: Lage::Gewitter,
            ab: 0.0,
            bis: f64::INFINITY,
        }),
        ..Default::default()
    }
}

#[test]
fn as_many_strikes_as_before() {
    let n = blitze(100.0, 60_100.0, &gewitter()).len() as f64;
    let pause = 60_000.0 / n;
    assert!((pause - MITTLERE_PAUSE).abs() < 0.3, "mean gap {pause}");
}

#[test]
fn no_strikes_in_clear_weather() {
    let e = Einstellung {
        manuell: Some(Manuell {
            lage: Lage::Klar,
            ab: 0.0,
            bis: f64::INFINITY,
        }),
        ..Default::default()
    };
    assert!(blitze(100.0, 10_000.0, &e).is_empty());
}

#[test]
fn frame_rate_does_not_matter() {
    let e = gewitter();
    let ganz = blitze(100.0, 400.0, &e);
    let mut stuecke = Vec::new();
    let mut t = 100.0;
    while t < 400.0 {
        let next = (t + 0.0171_f64).min(400.0);
        stuecke.extend(blitze(t, next, &e));
        t = next;
    }
    assert!(!ganz.is_empty());
    assert_eq!(ganz, stuecke);
}

#[test]
fn strikes_fall_near_and_far() {
    let alle = blitze(100.0, 60_100.0, &gewitter());
    let weit = |a: f64, b: f64| {
        let n = alle
            .iter()
            .filter(|s| (a..b).contains(&s.entfernung(0.0, 0.0)))
            .count();
        n as f64 / alle.len() as f64
    };
    assert!(weit(0.0, 500.0) > 0.08);
    assert!(weit(3000.0, RADIUS + 1.0) > 0.25);
    assert!((weit(0.0, RADIUS + 1.0) - 1.0).abs() < 1e-9);
}

#[test]
fn far_means_later_and_dimmer() {
    assert!((verzoegerung(3430.0) - 10.0).abs() < 1e-9);
    assert!(helligkeit(1.0, 100.0) > 0.95);
    assert!(helligkeit(1.0, 4000.0) < 0.3);
}
