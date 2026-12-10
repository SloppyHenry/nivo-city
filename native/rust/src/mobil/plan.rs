//! The city map for the phone and the HUD: every street and path of the map (not only the
//! routed car roads) simplified to whole metres, and the buildings.

use serde::Serialize;

use super::netz::{Netz, Punkt, abstand};

/// Douglas-Peucker tolerance in m.
const TOLERANZ: f64 = 2.0;

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Strasse {
    /// Class as in `StreetGraph.Class`.
    pub k: i64,
    pub p: Vec<[i64; 2]>,
}

/// A building: height in whole metres and its outline.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Gebaeude {
    pub h: i64,
    pub p: Vec<[i64; 2]>,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Plan {
    pub strassen: Vec<Strasse>,
    /// Sent in parts (`teil`), not with the plan.
    #[serde(skip)]
    pub gebaeude: Vec<Gebaeude>,
    /// `[min_x, min_z, max_x, max_z]`.
    pub grenzen: [i64; 4],
}

fn strecke_abstand(p: Punkt, a: Punkt, b: Punkt) -> f64 {
    let seg = (b.0 - a.0, b.1 - a.1);
    let len2 = seg.0 * seg.0 + seg.1 * seg.1;
    if len2 < 1e-12 {
        return abstand(p, a);
    }
    let t = (((p.0 - a.0) * seg.0 + (p.1 - a.1) * seg.1) / len2).clamp(0.0, 1.0);
    abstand(p, (a.0 + seg.0 * t, a.1 + seg.1 * t))
}

fn vereinfachen(p: &[Punkt], out: &mut Vec<Punkt>) {
    let (Some(&a), Some(&b)) = (p.first(), p.last()) else {
        return;
    };
    let mut best = (0.0, 0);
    for (i, &q) in p.iter().enumerate().take(p.len() - 1).skip(1) {
        let d = strecke_abstand(q, a, b);
        if d > best.0 {
            best = (d, i);
        }
    }
    if best.0 > TOLERANZ {
        vereinfachen(&p[..=best.1], out);
        out.pop();
        vereinfachen(&p[best.1..], out);
    } else {
        out.push(a);
        out.push(b);
    }
}

pub fn plan(netz: &Netz) -> Plan {
    let mut grenzen = [i64::MAX, i64::MAX, i64::MIN, i64::MIN];
    let strassen = netz
        .alle_strassen
        .iter()
        .map(|(klasse, punkte)| {
            let mut kurz = Vec::new();
            vereinfachen(punkte, &mut kurz);
            let mut p: Vec<[i64; 2]> = kurz
                .iter()
                .map(|q| [q.0.round() as i64, q.1.round() as i64])
                .collect();
            p.dedup();
            for q in &p {
                grenzen = [
                    grenzen[0].min(q[0]),
                    grenzen[1].min(q[1]),
                    grenzen[2].max(q[0]),
                    grenzen[3].max(q[1]),
                ];
            }
            Strasse { k: *klasse, p }
        })
        .collect();
    let gebaeude = netz
        .haeuser
        .iter()
        .filter_map(|h| {
            let mut ring = h.punkte.clone();
            ring.push(h.punkte[0]);
            let mut kurz = Vec::new();
            vereinfachen(&ring, &mut kurz);
            kurz.pop();
            let mut p: Vec<[i64; 2]> = kurz
                .iter()
                .map(|q| [q.0.round() as i64, q.1.round() as i64])
                .collect();
            p.dedup();
            (p.len() >= 3).then(|| Gebaeude {
                h: h.hoehe.round() as i64,
                p,
            })
        })
        .collect();
    if grenzen[0] > grenzen[2] {
        grenzen = [0, 0, 0, 0];
    }
    Plan {
        strassen,
        gebaeude,
        grenzen,
    }
}

/// Buildings per part of `gebaeude` (about 40 KB).
pub const JE_TEIL: usize = 500;

/// Part `nr` of the buildings: `{teil, teile, gebaeude}`.
pub fn teil(plan: &Plan, nr: usize) -> serde_json::Value {
    let teile = plan.gebaeude.len().div_ceil(JE_TEIL).max(1);
    let von = (nr * JE_TEIL).min(plan.gebaeude.len());
    let bis = (von + JE_TEIL).min(plan.gebaeude.len());
    serde_json::json!({"teil": nr, "teile": teile, "gebaeude": &plan.gebaeude[von..bis]})
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::super::netz::tests::gitter;
    use super::*;

    #[test]
    fn keeps_corners_and_drops_straight_points() {
        let netz = Netz::lesen(&json!({
            "knoten": [[0, 0], [100, 50]],
            "kanten": [{"a": 0, "b": 1, "klasse": 3,
                "punkte": [[0, 0], [50, 0.5], [100, 0], [100, 50]]}],
        }));
        let p = plan(&netz);
        assert_eq!(p.strassen[0].p, vec![[0, 0], [100, 0], [100, 50]]);
        assert_eq!(p.grenzen, [0, 0, 100, 50]);
    }

    #[test]
    fn buildings_come_in_parts() {
        let mut p = plan(&gitter());
        let haus = Gebaeude {
            h: 9,
            p: vec![[0, 0], [1, 0], [1, 1]],
        };
        p.gebaeude = vec![haus; JE_TEIL + 3];
        assert_eq!(teil(&p, 0)["teile"], 2);
        assert_eq!(teil(&p, 1)["gebaeude"].as_array().unwrap().len(), 3);
        assert!(teil(&p, 7)["gebaeude"].as_array().unwrap().is_empty());
        assert!(serde_json::to_value(&p).unwrap().get("gebaeude").is_none());
    }

    #[test]
    fn covers_the_grid() {
        let p = plan(&gitter());
        // 12 grid roads and the footpath: the map shows paths too.
        assert_eq!(p.strassen.len(), 13);
        assert_eq!(p.strassen[12].k, 6);
        assert_eq!(p.grenzen, [0, 0, 200, 200]);
    }
}
