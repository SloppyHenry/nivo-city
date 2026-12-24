use super::super::ausblick::Ausblick;
use super::super::grundriss::plan;
use super::super::layout::GLASS;
use super::super::wohnung::{adresse, zuschnitt};
use super::*;

/// (model, storey, number) of every home in `einheiten.json`; number 0: a whole house, the
/// storey is its number of levels then.
fn alle() -> Vec<(String, i64, i64)> {
    let text = include_str!("../../../../resources/interiors/einheiten.json");
    let v: serde_json::Value = serde_json::from_str(text).unwrap();
    let mut out = Vec::new();
    for (modell, etagen) in v.as_object().unwrap() {
        for (i, n) in etagen.as_array().unwrap().iter().enumerate() {
            let n = n.as_i64().unwrap();
            if n < 0 {
                out.push((modell.clone(), -n, 0));
            }
            out.extend((1..=n).map(|nr| (modell.clone(), i as i64, nr)));
        }
    }
    out
}

fn plan_von(modell: &str, stock: i64, nr: i64) -> Grundriss {
    let ort = if nr == 0 {
        format!("0.{stock}")
    } else {
        format!("{stock}.{nr}")
    };
    let a = adresse(&format!("{modell}@10,20#{ort}")).unwrap();
    plan(&zuschnitt(&a), 0.0, 0.0)
}

#[test]
fn every_facade_window_has_its_counterpart() {
    let mut geprueft = 0;
    for (modell, stock, nr) in alle() {
        let von = if nr == 0 { 0 } else { stock };
        let Some(a) = Ausblick::im_modell(&modell, von, nr) else {
            continue;
        };
        let g = plan_von(&modell, stock, nr);
        for lv in 0..g.etagen {
            let ab = g.hoehe * lv as f64;
            let auf = |p: &&Platz| (ab..ab + g.hoehe).contains(&p.hoehe[0]);
            for wand in 0..4 {
                let soll = a.fenster(lv).iter().filter(|f| f.wand == wand);
                let ist: Vec<&Platz> = g
                    .fenster
                    .iter()
                    .filter(auf)
                    .filter(|p| p.wand == wand)
                    .collect();
                let wo = format!("{modell} {stock}.{nr} level {lv} wall {wand}");
                let mut n = 0;
                for f in soll {
                    n += 1;
                    let gleich = |p: &&&Platz| {
                        (p.tuer, p.bogen, p.rahmen, p.sprossen[1])
                            == (f.tuer, f.bogen, f.rahmen, f.sprossen[1])
                    };
                    assert!(ist.iter().any(|p| gleich(&p)), "{wo}: {f:?}");
                }
                assert!(ist.len() >= n, "{wo}: {} of {n}", ist.len());
                assert!(n > 0 || ist.is_empty(), "{wo}: window without counterpart");
                geprueft += n;
            }
        }
    }
    assert!(geprueft > 3000, "{geprueft}");
}

#[test]
fn windows_keep_clear_of_each_other_and_of_inner_walls() {
    for (modell, stock, nr) in alle() {
        let g = plan_von(&modell, stock, nr);
        for (i, p) in g.fenster.iter().enumerate() {
            let wo = format!("{modell} {stock}.{nr}: {p:?}");
            assert!(p.lage[1] - p.lage[0] > 0.2, "{wo}");
            assert!(p.lage[0] >= T - 1e-6, "{wo}");
            assert!(p.hoehe[1] > p.hoehe[0] + 0.3, "{wo}");
            for q in g.fenster[..i].iter().filter(|q| q.wand == p.wand) {
                let frei = |a: Strecke, b: Strecke| a[1] <= b[0] + 1e-6 || b[1] <= a[0] + 1e-6;
                assert!(frei(p.lage, q.lage) || frei(p.hoehe, q.hoehe), "{wo} {q:?}");
            }
        }
        for g0 in g.blocks.iter().filter(|b| b.role == GLASS) {
            for b in g.blocks.iter().filter(|b| b.role == PARTITION) {
                let drin =
                    (0..3).all(|k| b.min[k] < g0.max[k] - 0.01 && b.max[k] > g0.min[k] + 0.01);
                assert!(!drin, "{modell} {stock}.{nr}: inner wall in a window");
            }
        }
    }
}

#[test]
fn crowded_windows_shrink_but_keep_their_order() {
    let s = |mitte: f64| Saeule {
        mitte,
        breite: 1.0,
        plaetze: vec![Platz::glatt(HINTEN, [mitte - 0.5, mitte + 0.5], [1.0, 2.0])],
    };
    let p = ruecken([0.0, 2.2], vec![s(0.2), s(1.0), s(1.8)]);
    assert_eq!(p.len(), 3);
    assert!(p[0].lage[0] >= -1e-9 && p[2].lage[1] <= 2.2 + 1e-9, "{p:?}");
    assert!(
        p.windows(2)
            .all(|p| p[0].lage[1] + RAND <= p[1].lage[0] + 1e-9)
    );
    let weit = ruecken([0.0, 9.0], vec![s(4.0)]);
    assert_eq!(weit[0].lage, [3.5, 4.5], "room enough: stays");
}
