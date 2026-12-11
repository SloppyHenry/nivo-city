//! The road network for navigation: nodes and edges with polylines on the xz plane, read from
//! the JSON the game builds out of `StreetGraph` (`MobilNet.export` in GDScript).

use std::collections::HashMap;
use std::sync::LazyLock;

use serde_json::Value;

pub type Punkt = (f64, f64);

/// Classes the navigation drives on, as in `StreetGraph.CAR_CLASSES`.
const AUTO_KLASSEN: [i64; 6] = [0, 1, 2, 3, 9, 10];
/// Highway and ramp: no charging stations there.
pub const SCHNELL_KLASSEN: [i64; 2] = [9, 10];
const MAX_KNOTEN: usize = 200_000;

#[derive(Clone, Debug, PartialEq)]
pub struct Kante {
    pub a: usize,
    pub b: usize,
    pub klasse: i64,
    /// Roadway width in m.
    pub breite: f64,
    /// Points from node `a` to node `b`, both included.
    pub punkte: Vec<Punkt>,
    pub laenge: f64,
}

/// Height of every building model in m (`tools/dev/karten/modell_hoehen.gd`).
static HOEHEN: LazyLock<HashMap<String, f64>> = LazyLock::new(|| {
    serde_json::from_str(include_str!("hoehen.json")).expect("hoehen.json is checked by the tests")
});
/// Is the height of `modell` in the built-in table? Other models are measured by the game.
pub fn hoehe_bekannt(modell: &str) -> bool {
    HOEHEN.contains_key(modell)
}

/// Height of a model missing from the table and not measured, in m.
const HOEHE_UNBEKANNT: f64 = 10.0;
const MAX_HAEUSER: usize = 20_000;

/// A building for the 3D map: outline and height.
#[derive(Clone, Debug, PartialEq)]
pub struct Haus {
    pub punkte: Vec<Punkt>,
    pub hoehe: f64,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Netz {
    pub haeuser: Vec<Haus>,
    /// Every street of the map with its class, also paths and lanes, for the map display
    /// (orientation works without navigation and on maps without car roads).
    pub alle_strassen: Vec<(i64, Vec<Punkt>)>,
    pub knoten: Vec<Punkt>,
    pub kanten: Vec<Kante>,
    /// Edge indices per node.
    pub an: Vec<Vec<usize>>,
}

pub fn abstand(a: Punkt, b: Punkt) -> f64 {
    (a.0 - b.0).hypot(a.1 - b.1)
}

pub fn laenge(punkte: &[Punkt]) -> f64 {
    punkte.windows(2).map(|w| abstand(w[0], w[1])).sum()
}

fn punkt(v: &Value) -> Option<Punkt> {
    let p = v.as_array()?;
    let (x, z) = (p.first()?.as_f64()?, p.get(1)?.as_f64()?);
    (x.is_finite() && z.is_finite()).then_some((x, z))
}

/// Where on an edge a point lies: edge index, distance from node `a` along it, the foot point.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Lage {
    pub kante: usize,
    pub weg: f64,
    pub fuss: Punkt,
    pub abstand: f64,
}

impl Netz {
    /// `{"knoten": [[x, z], …], "kanten": [{"a", "b", "klasse", "breite", "punkte": [[x, z], …]}]}`.
    /// Only car classes are routed on; every class goes to [Netz::alle_strassen]. Broken entries
    /// are dropped.
    pub fn lesen(v: &Value) -> Netz {
        let mut netz = Netz::default();
        let knoten = v.get("knoten").and_then(Value::as_array);
        for k in knoten.into_iter().flatten().take(MAX_KNOTEN) {
            netz.knoten.push(punkt(k).unwrap_or((0.0, 0.0)));
        }
        let kanten = v.get("kanten").and_then(Value::as_array);
        // Streets outside the graph (residential streets, paths): only shown on the map.
        for w in v
            .get("wege")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
        {
            let klasse = w.get("klasse").and_then(Value::as_f64).unwrap_or(-1.0) as i64;
            let punkte: Vec<Punkt> = w
                .get("punkte")
                .and_then(Value::as_array)
                .into_iter()
                .flatten()
                .filter_map(punkt)
                .collect();
            if klasse >= 0 && punkte.len() >= 2 && netz.alle_strassen.len() < MAX_KNOTEN {
                netz.alle_strassen.push((klasse, punkte));
            }
        }
        for k in kanten.into_iter().flatten() {
            if let Some(kante) = netz.kante(k) {
                netz.alle_strassen
                    .push((kante.klasse, kante.punkte.clone()));
                if AUTO_KLASSEN.contains(&kante.klasse) {
                    netz.kanten.push(kante);
                }
            }
        }
        let haeuser = v.get("gebaeude").and_then(Value::as_array);
        for h in haeuser.into_iter().flatten().take(MAX_HAEUSER) {
            let punkte: Vec<Punkt> = h
                .get("punkte")
                .and_then(Value::as_array)
                .into_iter()
                .flatten()
                .filter_map(punkt)
                .collect();
            if punkte.len() < 3 {
                continue;
            }
            let modell = h.get("modell").and_then(Value::as_str).unwrap_or("");
            let skala = h.get("skala").and_then(Value::as_f64).unwrap_or(1.0);
            // A measured height (models of the map that the table lacks) wins over the table.
            let gemessen = h
                .get("hoehe")
                .and_then(Value::as_f64)
                .filter(|v| v.is_finite() && *v > 0.0);
            let hoehe = gemessen
                .or_else(|| HOEHEN.get(modell).copied())
                .unwrap_or(HOEHE_UNBEKANNT)
                * skala;
            netz.haeuser.push(Haus {
                punkte,
                hoehe: hoehe.clamp(1.0, 1000.0),
            });
        }
        netz.an = vec![Vec::new(); netz.knoten.len()];
        for (i, k) in netz.kanten.iter().enumerate() {
            netz.an[k.a].push(i);
            if k.b != k.a {
                netz.an[k.b].push(i);
            }
        }
        netz
    }

    fn kante(&self, v: &Value) -> Option<Kante> {
        let klasse = v.get("klasse")?.as_f64()? as i64;
        let a = v.get("a")?.as_f64()? as usize;
        let b = v.get("b")?.as_f64()? as usize;
        if a >= self.knoten.len() || b >= self.knoten.len() {
            return None;
        }
        let mut punkte: Vec<Punkt> = v
            .get("punkte")?
            .as_array()?
            .iter()
            .filter_map(punkt)
            .collect();
        if punkte.len() < 2 {
            punkte = vec![self.knoten[a], self.knoten[b]];
        }
        let breite = v.get("breite").and_then(Value::as_f64).unwrap_or(8.0);
        let laenge = laenge(&punkte);
        Some(Kante {
            a,
            b,
            klasse,
            breite: breite.clamp(2.0, 40.0),
            punkte,
            laenge,
        })
    }

    /// The nearest point on the network to `p`; `None` without edges.
    pub fn lage(&self, p: Punkt) -> Option<Lage> {
        let mut best: Option<Lage> = None;
        for (i, k) in self.kanten.iter().enumerate() {
            let mut weg = 0.0;
            for w in k.punkte.windows(2) {
                let (a, b) = (w[0], w[1]);
                let seg = (b.0 - a.0, b.1 - a.1);
                let len2 = seg.0 * seg.0 + seg.1 * seg.1;
                let t = if len2 < 1e-12 {
                    0.0
                } else {
                    (((p.0 - a.0) * seg.0 + (p.1 - a.1) * seg.1) / len2).clamp(0.0, 1.0)
                };
                let fuss = (a.0 + seg.0 * t, a.1 + seg.1 * t);
                let d = abstand(p, fuss);
                if best.is_none_or(|b| d < b.abstand) {
                    best = Some(Lage {
                        kante: i,
                        weg: weg + len2.sqrt() * t,
                        fuss,
                        abstand: d,
                    });
                }
                weg += len2.sqrt();
            }
        }
        best
    }
}

/// The part of `punkte` between distances `von` and `bis` along it (`von > bis` runs backwards).
pub fn stueck(punkte: &[Punkt], von: f64, bis: f64) -> Vec<Punkt> {
    if von > bis {
        let mut out = stueck(punkte, bis, von);
        out.reverse();
        return out;
    }
    let mut out = vec![an_stelle(punkte, von)];
    let mut weg = 0.0;
    for w in punkte.windows(2) {
        weg += abstand(w[0], w[1]);
        if weg > von && weg < bis {
            out.push(w[1]);
        }
    }
    out.push(an_stelle(punkte, bis));
    out.dedup();
    out
}

/// The point at distance `weg` along `punkte`.
pub fn an_stelle(punkte: &[Punkt], weg: f64) -> Punkt {
    let mut rest = weg.max(0.0);
    for w in punkte.windows(2) {
        let d = abstand(w[0], w[1]);
        if rest <= d && d > 0.0 {
            let t = rest / d;
            return (
                w[0].0 + (w[1].0 - w[0].0) * t,
                w[0].1 + (w[1].1 - w[0].1) * t,
            );
        }
        rest -= d;
    }
    *punkte.last().unwrap_or(&(0.0, 0.0))
}

#[cfg(test)]
pub mod tests {
    use serde_json::json;

    use super::*;

    /// A 3 × 3 grid of 100 m blocks, nodes 0..9 row by row, plus a footpath that must be dropped.
    pub fn gitter() -> Netz {
        let mut knoten = Vec::new();
        for z in 0..3 {
            for x in 0..3 {
                knoten.push(json!([x as f64 * 100.0, z as f64 * 100.0]));
            }
        }
        let mut kanten = Vec::new();
        for z in 0..3 {
            for x in 0..3 {
                let i = z * 3 + x;
                if x < 2 {
                    kanten.push(
                        json!({"a": i, "b": i + 1, "klasse": 3, "breite": 8.0, "punkte": []}),
                    );
                }
                if z < 2 {
                    kanten.push(
                        json!({"a": i, "b": i + 3, "klasse": 3, "breite": 8.0, "punkte": []}),
                    );
                }
            }
        }
        kanten.push(json!({"a": 0, "b": 8, "klasse": 6, "punkte": []}));
        Netz::lesen(&json!({"knoten": knoten, "kanten": kanten}))
    }

    #[test]
    fn reads_only_car_edges() {
        let n = gitter();
        assert_eq!((n.knoten.len(), n.kanten.len()), (9, 12));
        // The footpath diagonal is not routed on but shown on the map.
        assert_eq!(n.alle_strassen.len(), 13);
        assert_eq!(n.alle_strassen[12].0, 6);
        let mit_weg = Netz::lesen(&json!({"wege": [
            {"klasse": 7, "punkte": [[0, 0], [5, 5]]},
            {"klasse": 4, "punkte": [[0, 0]]},
        ]}));
        assert_eq!((mit_weg.alle_strassen.len(), mit_weg.kanten.len()), (1, 0));
        assert_eq!(n.an[4].len(), 4);
        assert!((n.kanten[0].laenge - 100.0).abs() < 1e-9);
    }

    #[test]
    fn reads_buildings_with_model_heights() {
        let n = Netz::lesen(&json!({"gebaeude": [
            {"modell": "wolkenkratzer/wk_nadel", "skala": 1.0, "punkte": [[0, 0], [10, 0], [10, 10]]},
            {"modell": "gibts/nicht", "skala": 2.0, "punkte": [[0, 0], [10, 0], [10, 10]]},
            {"modell": "x", "punkte": [[0, 0], [1, 1]]},
            {"modell": "eigene/karte", "skala": 2.0, "hoehe": 7.5, "punkte": [[0, 0], [10, 0], [10, 10]]},
        ]}));
        assert_eq!(n.haeuser.len(), 3);
        assert_eq!(n.haeuser[2].hoehe, 15.0);
        assert!(hoehe_bekannt("wolkenkratzer/wk_nadel") && !hoehe_bekannt("eigene/karte"));
        assert!(n.haeuser[0].hoehe > 300.0);
        assert_eq!(n.haeuser[1].hoehe, 20.0);
        assert!(HOEHEN.len() > 50);
    }

    #[test]
    fn finds_the_nearest_spot() {
        let l = gitter().lage((40.0, 7.0)).unwrap();
        assert_eq!(l.fuss, (40.0, 0.0));
        assert!((l.weg - 40.0).abs() < 1e-9 && (l.abstand - 7.0).abs() < 1e-9);
    }

    #[test]
    fn cuts_pieces_both_ways() {
        let p = [(0.0, 0.0), (10.0, 0.0), (10.0, 10.0)];
        assert_eq!(
            stueck(&p, 5.0, 15.0),
            vec![(5.0, 0.0), (10.0, 0.0), (10.0, 5.0)]
        );
        assert_eq!(
            stueck(&p, 15.0, 5.0),
            vec![(10.0, 5.0), (10.0, 0.0), (5.0, 0.0)]
        );
    }
}
