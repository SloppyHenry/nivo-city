//! Navigation on the network: the fastest route between two points (A* on travel time, every
//! street both ways, speed by road class), its arrival time and turn-by-turn steps.

use std::cmp::Ordering;
use std::collections::BinaryHeap;

use serde::Serialize;

use super::netz::{Lage, Netz, Punkt, abstand, laenge, stueck};

/// Farther from the road than this a start or goal is not found.
pub const MAX_ABSTAND: f64 = 400.0;
/// Off the route by more than this the game asks for a new one.
pub const ABSEITS_M: f64 = 35.0;
/// Closer to the goal than this along the route counts as arrived.
pub const ANKOMMEN_M: f64 = 25.0;

pub fn abseits(abstand: f64) -> bool {
    abstand > ABSEITS_M
}

pub fn angekommen(abstand: f64, rest: f64) -> bool {
    rest < ANKOMMEN_M && abstand < ANKOMMEN_M
}

/// Speed in m/s on a road class (`StreetGraph.Class`); unknown classes drive like the grid.
pub fn tempo(klasse: i64) -> f64 {
    match klasse {
        9 => 27.8,      // highway, 100 km/h
        0 | 10 => 16.7, // main road and ramp, 60 km/h
        1 => 13.9,      // boulevard, 50 km/h
        2 => 11.1,      // collector, 40 km/h
        _ => 8.3,       // grid, 30 km/h
    }
}

/// Fastest speed of any class, for the A* estimate (never overestimates the time left).
const MAX_TEMPO: f64 = 27.8;
/// Extra seconds at a turn, so routes with fewer turns win ties.
const ABBIEGE_S: f64 = 4.0;
/// Below this angle in degrees a node is driven straight through without a step.
const GERADE_GRAD: f64 = 20.0;

/// One instruction: what to do (`links`, `rechts`, `leicht_links`, `leicht_rechts`,
/// `scharf_links`, `scharf_rechts`, `geradeaus`, `wenden`, `ziel`), where, and after how many
/// metres from the start of the route.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Schritt {
    pub art: String,
    pub x: f64,
    pub z: f64,
    pub bei_m: i64,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Route {
    /// Points from start to goal, rounded to 0.1 m.
    pub punkte: Vec<[f64; 2]>,
    pub meter: i64,
    /// Estimated driving time in s.
    pub sekunden: i64,
    pub schritte: Vec<Schritt>,
}

/// Signed turn angle in degrees from direction `a` to `b`; positive is right (+x facing +z
/// is left, as on the minimap).
pub fn winkel(a: Punkt, b: Punkt) -> f64 {
    let kreuz = a.0 * b.1 - a.1 * b.0;
    let punkt = a.0 * b.0 + a.1 * b.1;
    kreuz.atan2(punkt).to_degrees()
}

/// The step for a turn of `grad` degrees.
pub fn art(grad: f64) -> &'static str {
    let (a, rechts) = (grad.abs(), grad > 0.0);
    match a {
        a if a < GERADE_GRAD => "geradeaus",
        a if a < 50.0 => {
            if rechts {
                "leicht_rechts"
            } else {
                "leicht_links"
            }
        }
        a if a < 130.0 => {
            if rechts {
                "rechts"
            } else {
                "links"
            }
        }
        a if a < 170.0 => {
            if rechts {
                "scharf_rechts"
            } else {
                "scharf_links"
            }
        }
        _ => "wenden",
    }
}

fn richtung(a: Punkt, b: Punkt) -> Punkt {
    let d = abstand(a, b).max(1e-9);
    ((b.0 - a.0) / d, (b.1 - a.1) / d)
}

/// Turn-by-turn steps along `punkte`: a step at every turn of at least [GERADE_GRAD] on a node
/// in `kreuzungen` (slight ones only at crossings, `true`), plus `ziel` at the end.
fn schritte(punkte: &[Punkt], kreuzungen: &[(Punkt, bool)]) -> Vec<Schritt> {
    let mut out = Vec::new();
    let mut weg = 0.0;
    for i in 1..punkte.len() {
        weg += abstand(punkte[i - 1], punkte[i]);
        if i + 1 >= punkte.len() {
            break;
        }
        let p = punkte[i];
        let Some(&(_, abzweig)) = kreuzungen.iter().find(|(k, _)| abstand(*k, p) < 0.5) else {
            continue;
        };
        // Look a little back and ahead, so short pieces at the node do not decide the turn.
        let vor = (0..i)
            .rev()
            .map(|j| punkte[j])
            .find(|q| abstand(*q, p) > 3.0);
        let nach = (i + 1..punkte.len())
            .map(|j| punkte[j])
            .find(|q| abstand(*q, p) > 3.0);
        let (Some(vor), Some(nach)) = (vor, nach) else {
            continue;
        };
        let grad = winkel(richtung(vor, p), richtung(p, nach));
        let a = art(grad);
        // Straight on needs no instruction; slight bends only where the road forks.
        if a == "geradeaus" || !abzweig && grad.abs() < 50.0 {
            continue;
        }
        out.push(Schritt {
            art: a.to_string(),
            x: runde(p.0),
            z: runde(p.1),
            bei_m: weg.round() as i64,
        });
    }
    if let Some(&z) = punkte.last() {
        out.push(Schritt {
            art: "ziel".to_string(),
            x: runde(z.0),
            z: runde(z.1),
            bei_m: weg.round() as i64,
        });
    }
    out
}

fn runde(v: f64) -> f64 {
    (v * 10.0).round() / 10.0
}

/// The next step after the spot `gefahren_m` metres along the route: (index, metres to it).
pub fn naechster(schritte: &[Schritt], gefahren_m: f64) -> Option<(usize, f64)> {
    schritte
        .iter()
        .position(|s| s.bei_m as f64 > gefahren_m - 5.0)
        .map(|i| (i, (schritte[i].bei_m as f64 - gefahren_m).max(0.0)))
}

#[derive(PartialEq)]
struct Eintrag(f64, usize);

impl Eq for Eintrag {}

impl Ord for Eintrag {
    fn cmp(&self, other: &Self) -> Ordering {
        other.0.total_cmp(&self.0).then(other.1.cmp(&self.1))
    }
}

impl PartialOrd for Eintrag {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

fn runden(p: Punkt) -> [f64; 2] {
    [runde(p.0), runde(p.1)]
}

/// Ends of the edge with the driving time to them in s.
fn enden(netz: &Netz, l: &Lage) -> [(usize, f64); 2] {
    let k = &netz.kanten[l.kante];
    let v = tempo(k.klasse);
    [(k.a, l.weg / v), (k.b, (k.laenge - l.weg) / v)]
}

/// The fastest route from `von` to `nach`; `None` if either is too far from a road or
/// unreachable.
pub fn route(netz: &Netz, von: Punkt, nach: Punkt) -> Option<Route> {
    let s = netz.lage(von).filter(|l| l.abstand <= MAX_ABSTAND)?;
    let g = netz.lage(nach).filter(|l| l.abstand <= MAX_ABSTAND)?;
    let start = &netz.kanten[s.kante];
    let ziel = &netz.kanten[g.kante];
    // Search states: "arrived at a node over edge e", index 2e (at e.a) or 2e + 1 (at e.b), so
    // the turn cost depends on the direction one comes from.
    let zustand =
        |e: usize, k: usize| 2 * e + usize::from(netz.kanten[e].b == k && netz.kanten[e].a != k);
    let knoten_von = |z: usize| {
        let k = &netz.kanten[z / 2];
        if z % 2 == 1 { k.b } else { k.a }
    };
    // Direction of edge e when leaving node k, and when arriving at node k.
    let weg_von = |e: usize, k: usize| {
        let kante = &netz.kanten[e];
        let mut pts = kante.punkte.clone();
        if kante.a != k {
            pts.reverse();
        }
        let p = pts[0];
        let q = pts
            .iter()
            .copied()
            .find(|q| abstand(*q, p) > 3.0)
            .unwrap_or(*pts.last().unwrap_or(&p));
        richtung(p, q)
    };
    let an_bei = |e: usize, k: usize| {
        let (x, y) = weg_von(e, k);
        (-x, -y)
    };
    let kosten = |von_e: usize, k: usize, nach_e: usize| {
        let w = winkel(an_bei(von_e, k), weg_von(nach_e, k)).abs();
        if w >= GERADE_GRAD { ABBIEGE_S } else { 0.0 }
    };
    let schaetzung = |k: usize| abstand(netz.knoten[k], g.fuss) / MAX_TEMPO;
    let n = netz.kanten.len() * 2;
    let mut dist = vec![f64::INFINITY; n];
    let mut fertig = vec![false; n];
    let mut vor: Vec<Option<usize>> = vec![None; n];
    let mut heap = BinaryHeap::new();
    for (k, d) in enden(netz, &s) {
        let z = zustand(s.kante, k);
        if d < dist[z] {
            dist[z] = d;
            heap.push(Eintrag(d + schaetzung(k), z));
        }
    }
    let ziel_enden = enden(netz, &g);
    let mut best = f64::INFINITY;
    let mut ende: Option<usize> = None;
    while let Some(Eintrag(f, z)) = heap.pop() {
        if fertig[z] {
            continue;
        }
        if f >= best {
            break;
        }
        fertig[z] = true;
        let k = knoten_von(z);
        let d = dist[z];
        for (zk, rest) in ziel_enden {
            if zk == k {
                let t = d + rest + kosten(z / 2, k, g.kante);
                if t < best {
                    best = t;
                    ende = Some(z);
                }
            }
        }
        for &e in &netz.an[k] {
            let kante = &netz.kanten[e];
            let other = if kante.a == k { kante.b } else { kante.a };
            let nd = d + kante.laenge / tempo(kante.klasse) + kosten(z / 2, k, e);
            let nz = zustand(e, other);
            if nd < dist[nz] {
                dist[nz] = nd;
                vor[nz] = Some(z);
                heap.push(Eintrag(nd + schaetzung(other), nz));
            }
        }
    }
    let gerade = (s.kante == g.kante).then(|| (s.weg - g.weg).abs() / tempo(ziel.klasse));
    let n = netz.knoten.len();
    let mut punkte: Vec<Punkt> = vec![von];
    if gerade.is_some_and(|d| d <= best) {
        punkte.extend(stueck(&ziel.punkte, s.weg, g.weg));
    } else {
        // State chain back from the goal side; the first state is the start edge itself.
        let mut zustaende = vec![ende?];
        while let Some(p) = vor[*zustaende.last()?] {
            zustaende.push(p);
        }
        zustaende.reverse();
        let kette: Vec<usize> = zustaende.iter().map(|z| knoten_von(*z)).collect();
        let kanten: Vec<usize> = zustaende[1..].iter().map(|z| z / 2).collect();
        let ende = *kette.last()?;
        let erste = kette[0];
        let bis = if start.a == erste { 0.0 } else { start.laenge };
        punkte.extend(stueck(&start.punkte, s.weg, bis));
        for (i, &e) in kanten.iter().enumerate() {
            let k = &netz.kanten[e];
            let mut teil = k.punkte.clone();
            if k.a != kette[i] {
                teil.reverse();
            }
            punkte.extend(teil);
        }
        let von_weg = if ziel.a == ende { 0.0 } else { ziel.laenge };
        punkte.extend(stueck(&ziel.punkte, von_weg, g.weg));
    }
    punkte.push(nach);
    punkte.dedup_by(|a, b| abstand(*a, *b) < 0.05);
    let meter = laenge(&punkte).round() as i64;
    let sekunden = gerade.filter(|d| *d <= best).unwrap_or(best);
    let kreuzungen: Vec<(Punkt, bool)> = (0..n)
        .map(|k| (netz.knoten[k], netz.an[k].len() > 2))
        .collect();
    let schritte = schritte(&punkte, &kreuzungen);
    Some(Route {
        punkte: punkte.into_iter().map(runden).collect(),
        meter,
        sekunden: sekunden.round() as i64,
        schritte,
    })
}

/// Distance of `p` from the route line and the metres left to its end from the nearest spot.
pub fn lage_auf(punkte: &[[f64; 2]], p: Punkt) -> (f64, f64) {
    let pts: Vec<Punkt> = punkte.iter().map(|q| (q[0], q[1])).collect();
    let total = laenge(&pts);
    let (mut best, mut rest, mut weg) = (f64::INFINITY, total, 0.0);
    for w in pts.windows(2) {
        let (a, b) = (w[0], w[1]);
        let seg = (b.0 - a.0, b.1 - a.1);
        let len = seg.0.hypot(seg.1);
        let t = if len < 1e-9 {
            0.0
        } else {
            (((p.0 - a.0) * seg.0 + (p.1 - a.1) * seg.1) / (len * len)).clamp(0.0, 1.0)
        };
        let d = abstand(p, (a.0 + seg.0 * t, a.1 + seg.1 * t));
        if d < best {
            best = d;
            rest = total - weg - len * t;
        }
        weg += len;
    }
    if pts.len() == 1 {
        best = abstand(p, pts[0]);
        rest = 0.0;
    }
    (best, rest.max(0.0))
}

#[cfg(test)]
mod tests {
    use super::super::netz::tests::gitter;
    use super::*;

    #[test]
    fn drives_along_the_grid() {
        let r = route(&gitter(), (10.0, 3.0), (200.0, 190.0)).unwrap();
        assert_eq!(r.punkte.first(), Some(&[10.0, 3.0]));
        assert_eq!(r.punkte.last(), Some(&[200.0, 190.0]));
        // 3 m to the road, 190 m along x, 190 m along z.
        assert!((r.meter - 383).abs() <= 1, "{}", r.meter);
    }

    #[test]
    fn stays_on_one_edge_when_shorter() {
        let r = route(&gitter(), (10.0, 0.0), (80.0, 0.0)).unwrap();
        assert_eq!(r.meter, 70);
        assert_eq!(r.punkte.len(), 2);
    }

    #[test]
    fn turns_back_on_the_same_edge() {
        let r = route(&gitter(), (80.0, 0.0), (10.0, 0.0)).unwrap();
        assert_eq!(r.meter, 70);
    }

    #[test]
    fn refuses_far_points() {
        assert!(route(&gitter(), (0.0, 0.0), (5000.0, 0.0)).is_none());
        assert!(route(&Netz::default(), (0.0, 0.0), (1.0, 0.0)).is_none());
    }

    #[test]
    fn gives_turn_steps() {
        // Along x to (200, 0), then right? Facing +x, +z is right.
        let r = route(&gitter(), (10.0, 0.0), (200.0, 190.0)).unwrap();
        let arten: Vec<&str> = r.schritte.iter().map(|s| s.art.as_str()).collect();
        assert_eq!(arten.last(), Some(&"ziel"));
        assert!(
            arten
                .iter()
                .filter(|a| **a == "rechts" || **a == "links")
                .count()
                >= 1,
            "{arten:?}"
        );
        assert!(r.sekunden > 0);
        let erster = &r.schritte[0];
        assert!(erster.bei_m > 0 && erster.bei_m < r.meter);
    }

    #[test]
    fn prefers_fewer_turns_on_equal_length() {
        // Both L shapes are 400 m; the A* with turn costs must not zig-zag.
        let r = route(&gitter(), (0.0, 0.0), (200.0, 200.0)).unwrap();
        let abbiegen = r.schritte.iter().filter(|s| s.art != "ziel").count();
        assert_eq!(abbiegen, 1, "{:?}", r.schritte);
    }

    #[test]
    fn angles_and_kinds() {
        assert!((winkel((0.0, 1.0), (1.0, 0.0)) + 90.0).abs() < 1e-9); // facing +z, +x is left
        assert!((winkel((1.0, 0.0), (0.0, 1.0)) - 90.0).abs() < 1e-9); // facing +x, +z is right
        assert_eq!(art(90.0), "rechts");
        assert_eq!(art(-30.0), "leicht_links");
        assert_eq!(art(150.0), "scharf_rechts");
        assert_eq!(art(178.0), "wenden");
        assert_eq!(art(5.0), "geradeaus");
    }

    #[test]
    fn finds_the_next_step() {
        let s = |m| Schritt {
            art: "links".into(),
            x: 0.0,
            z: 0.0,
            bei_m: m,
        };
        let list = [s(100), s(300)];
        assert_eq!(naechster(&list, 40.0), Some((0, 60.0)));
        assert_eq!(naechster(&list, 120.0), Some((1, 180.0)));
        assert_eq!(naechster(&list, 400.0), None);
    }

    #[test]
    fn faster_roads_win() {
        // Grid 0→2 straight is 200 m at 30 km/h; make a fast detour and check the time drops.
        let mut n = gitter();
        for k in n.kanten.iter_mut() {
            k.klasse = 9;
        }
        let schnell = route(&n, (0.0, 0.0), (200.0, 0.0)).unwrap();
        let langsam = route(&gitter(), (0.0, 0.0), (200.0, 0.0)).unwrap();
        assert!(schnell.sekunden < langsam.sekunden);
    }

    #[test]
    fn measures_the_way_left() {
        let r = route(&gitter(), (0.0, 0.0), (200.0, 0.0)).unwrap();
        let (d, rest) = lage_auf(&r.punkte, (50.0, 4.0));
        assert!((d - 4.0).abs() < 1e-9 && (rest - 150.0).abs() < 1e-9);
    }
}
