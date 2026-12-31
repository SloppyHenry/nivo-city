//! Where the shops of `geschaeft.rs` stand: every kind picks buildings whose model name fits
//! (`modelle`), spread over the city; a kind without a fitting model takes another shop or
//! building, so every map (also an uploaded or edited one) has every basic kind; the special
//! shops (`nur_passend`) need a building of theirs or a free shop room. Vending machines
//! stand beside the doors of further buildings. Same buildings in any order, same shops.

use serde::{Deserialize, Serialize};

use super::geschaeft::{ARTEN, AUTOMAT, Art, BAR, CLUB};
use crate::einkauf;
use crate::hausart;
use crate::sim::crowd_classify::classify;
use crate::sim::crowd_places::Kind;
use crate::sim::nightlife;

/// One vending machine per this many buildings, within the limits.
const GEBAEUDE_JE_AUTOMAT: usize = 20;
const MIN_AUTOMATEN: usize = 2;
const MAX_AUTOMATEN: usize = 24;
/// Buildings a vending machine may stand at (no fountains, monuments …).
const HAEUSER: [Kind; 7] = [
    Kind::Building,
    Kind::Home,
    Kind::Shop,
    Kind::Snack,
    Kind::Food,
    Kind::Bar,
    Kind::Club,
];
/// Fenced works, their ruin and wind turbines: no shop and no vending machine moves in, however few houses
/// a map has.
const WERKE: [&str; 3] = ["kraftwerk/", "ruine/", "arbeit/windkraftanlage"];
/// Smallest sales room (m²) of a free shop room for kinds without a building of their own.
const LADENLOKAL_M2: f64 = 14.0;
/// Rounds in which the special shops pick free shop rooms.
const MAX_JE_ART: usize = 4;
/// A shop with big devices on show takes a room of this size if one is left (m²), or its small
/// goods find no place.
const SCHAURAUM_M2: f64 = 60.0;
/// The counter spot lies this far in front of the door (m).
const VOR_DER_TUER: f64 = 1.5;
/// A vending machine stands this far beside the door edge and out from the facade (m).
const AUTOMAT_SEITE: f64 = 0.9;
const AUTOMAT_VOR: f64 = 0.45;
/// The spot to use a vending machine lies this far in front of it (m).
const VOR_AUTOMAT: f64 = 0.9;

/// A building's entrance: model ("group/name"), door point, outward direction, door width.
#[derive(Clone, Debug, PartialEq)]
pub struct Gebaeude {
    pub modell: String,
    pub x: f64,
    pub z: f64,
    pub ox: f64,
    pub oz: f64,
    pub breite: f64,
}

/// A shop or vending machine in the city.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Ort {
    /// Stable id from kind and position, the same on every client and the server.
    pub id: String,
    pub art: String,
    /// Index into the buildings handed in.
    pub gebaeude: usize,
    /// Where the player stands to shop (m).
    pub x: f64,
    pub z: f64,
    /// Where the vending machine itself stands (shops: the door).
    pub px: f64,
    pub pz: f64,
    /// Facing out of the building.
    pub ox: f64,
    pub oz: f64,
    /// Height above the ground of the house (m) for a counter inside or on the roof, else 0.
    #[serde(default)]
    pub hoch: f64,
}

fn ort(art: &str, i: usize, g: &Gebaeude) -> Ort {
    let len = g.ox.hypot(g.oz).max(1e-9);
    let (ox, oz) = (g.ox / len, g.oz / len);
    let (mut px, mut pz) = (g.x, g.z);
    let (x, z) = if art == AUTOMAT {
        // The side away from where the crowd lingers (see `CityPlaces`).
        let seite = g.breite * 0.5 + AUTOMAT_SEITE;
        px += oz * seite + ox * AUTOMAT_VOR;
        pz += -ox * seite + oz * AUTOMAT_VOR;
        (px + ox * VOR_AUTOMAT, pz + oz * VOR_AUTOMAT)
    } else {
        (g.x + ox * VOR_DER_TUER, g.z + oz * VOR_DER_TUER)
    };
    Ort {
        id: format!("{}@{}_{}", art, px.round() as i64, pz.round() as i64),
        art: art.to_string(),
        gebaeude: i,
        x,
        z,
        px,
        pz,
        ox,
        oz,
        hoch: 0.0,
    }
}

/// The counters of the pub, bar or club `g`, in front of its tills.
fn theken(i: usize, g: &Gebaeude) -> Vec<Ort> {
    let Some(haus) = nightlife::house(&g.modell) else {
        return Vec::new();
    };
    let art = match nightlife::kind(&g.modell) {
        Kind::Club => CLUB,
        _ => BAR,
    };
    let frame = nightlife::Frame::new(
        [0.0, -1.0],
        [g.ox as f32, g.oz as f32],
        haus.tuer,
        [g.x as f32, g.z as f32],
    );
    let theke = |(p, d): ([f32; 3], [f32; 2])| {
        let (at, out) = (frame.at([p[0], p[2]]), frame.turn(d));
        let (x, z) = (f64::from(at[0]), f64::from(at[1]));
        Ort {
            id: format!("{art}@{}_{}", x.round() as i64, z.round() as i64),
            art: art.to_string(),
            gebaeude: i,
            x,
            z,
            px: x,
            pz: z,
            ox: f64::from(out[0]),
            oz: f64::from(out[1]),
            hoch: f64::from(p[1]),
        }
    };
    nightlife::tills(&g.modell).into_iter().map(theke).collect()
}

fn abstand(a: &Gebaeude, b: &Gebaeude) -> f64 {
    (a.x - b.x).hypot(a.z - b.z)
}

/// From `kandidaten` (indices into `g`) the one farthest from all `schon`; ties keep the
/// earlier one. With nothing chosen yet the first one.
fn weitester(g: &[Gebaeude], kandidaten: &[usize], schon: &[usize]) -> Option<usize> {
    let mut best: Option<(usize, f64)> = None;
    for &k in kandidaten {
        let d = schon
            .iter()
            .map(|&s| abstand(&g[k], &g[s]))
            .fold(f64::INFINITY, f64::min);
        if best.is_none_or(|(_, bd)| d > bd) {
            best = Some((k, d));
        }
    }
    best.map(|(k, _)| k)
}

/// Shops and vending machines for the buildings `g`.
pub fn verteilen(g: &[Gebaeude]) -> Vec<Ort> {
    let da = |i: &usize| g[*i].x.is_finite() && g[*i].z.is_finite();
    // Pubs and clubs sell at their own counters and take no other shop.
    let nachts = |i: &usize| nightlife::house(&g[*i].modell).is_some();
    let mut reihe: Vec<usize> = (0..g.len())
        .filter(|i| {
            da(i)
                && !nachts(i)
                && !WERKE.iter().any(|w| g[*i].modell.starts_with(w))
                && classify(&g[*i].modell).is_some()
        })
        .collect();
    reihe.sort_by(|&a, &b| {
        (g[a].modell.as_str(), g[a].x, g[a].z)
            .partial_cmp(&(g[b].modell.as_str(), g[b].x, g[b].z))
            .unwrap_or(std::cmp::Ordering::Equal)
    });
    let mut frei = vec![true; g.len()];
    let mut alle: Vec<usize> = Vec::new();
    let mut out = Vec::new();
    let name = |i: usize| g[i].modell.rsplit('/').next().unwrap_or("").to_string();
    // No shop opens in a home, whatever its name says (`haus_baecker_wohnen`).
    let wohnhaus = |i: usize| hausart::art(&g[i].modell) == Some(hausart::Art::Wohnhaus);
    let passt = |i: usize, art: &Art| {
        !wohnhaus(i) && art.modelle.iter().any(|w| name(i).contains(w.as_str()))
    };
    let arten: Vec<&Art> = ARTEN
        .iter()
        .filter(|a| ![AUTOMAT, BAR, CLUB].contains(&a.id.as_str()))
        .collect();
    // First every kind takes the buildings whose model fits it ...
    let mut je_art: Vec<Vec<usize>> = Vec::new();
    for art in &arten {
        let mut eigene: Vec<usize> = Vec::new();
        while eigene.len() < art.anzahl {
            let rest: Vec<usize> = reihe
                .iter()
                .copied()
                .filter(|&i| frei[i] && passt(i, art))
                .collect();
            let Some(i) = weitester(g, &rest, &eigene) else {
                break;
            };
            frei[i] = false;
            eigene.push(i);
        }
        alle.extend(&eigene);
        je_art.push(eigene);
    }
    // A house furnished as a shop of its own kind (bakery) is no free shop room.
    let flaeche = |i: usize| {
        einkauf::raum(&g[i].modell).map_or(0.0, |r| {
            let [x0, z0, x1, z1] = r.raum;
            if r.plaene.is_empty() {
                (x1 - x0) * (z1 - z0)
            } else {
                0.0
            }
        })
    };
    let lokal = |i: usize| !wohnhaus(i) && flaeche(i) >= LADENLOKAL_M2;
    // ... then a kind without one takes a free shop room, a shop or a building no kind asks
    // for ...
    let laden = [Kind::Shop, Kind::Snack, Kind::Food, Kind::Bar];
    let leer = arten.iter().zip(&mut je_art).filter(|(_, e)| e.is_empty());
    let (mut passend, ueberall): (Vec<_>, Vec<_>) = leer.partition(|(a, _)| a.nur_passend);
    for (art, eigene) in ueberall {
        for stufe in 0..3 {
            let geht = |i: usize| {
                let von = classify(&g[i].modell);
                match stufe {
                    0 => art.begehbar() && lokal(i),
                    1 => von.is_some_and(|k| laden.contains(&k)),
                    _ => von == Some(Kind::Building),
                }
            };
            let rest: Vec<usize> = reihe
                .iter()
                .copied()
                .filter(|&i| {
                    frei[i] && geht(i) && (stufe == 0 || !arten.iter().any(|a| passt(i, a)))
                })
                .collect();
            if let Some(i) = weitester(g, &rest, &alle) {
                frei[i] = false;
                eigene.push(i);
                alle.push(i);
                break;
            }
        }
    }
    // ... and the special shops share the free shop rooms, spread over the city.
    let lokale: Vec<usize> = reihe.iter().copied().filter(|&i| lokal(i)).collect();
    // The one that needs a big room chooses first.
    passend.sort_by_key(|(a, _)| a.form != "elektro");
    for runde in 0..MAX_JE_ART {
        for (art, eigene) in &mut passend {
            let rest: Vec<usize> = lokale.iter().copied().filter(|&i| frei[i]).collect();
            if runde >= art.anzahl {
                continue;
            }
            let weit: Vec<usize> = (rest.iter().copied())
                .filter(|&i| art.form == "elektro" && flaeche(i) >= SCHAURAUM_M2)
                .collect();
            let wahl = if weit.is_empty() { &rest } else { &weit };
            let Some(i) = weitester(g, wahl, &alle) else {
                break;
            };
            frei[i] = false;
            eigene.push(i);
            alle.push(i);
        }
    }
    for (art, eigene) in arten.iter().zip(&je_art) {
        for &i in eigene {
            out.push(ort(&art.id, i, &g[i]));
        }
    }
    let gebaeude = reihe.len();
    let anzahl = (gebaeude / GEBAEUDE_JE_AUTOMAT).clamp(MIN_AUTOMATEN, MAX_AUTOMATEN);
    for _ in 0..anzahl {
        let rest: Vec<usize> = reihe
            .iter()
            .copied()
            .filter(|&i| frei[i] && classify(&g[i].modell).is_some_and(|k| HAEUSER.contains(&k)))
            .collect();
        let Some(i) = weitester(g, &rest, &alle) else {
            break;
        };
        frei[i] = false;
        alle.push(i);
        out.push(ort(AUTOMAT, i, &g[i]));
    }
    for i in (0..g.len()).filter(|i| da(i) && nachts(i)) {
        out.extend(theken(i, &g[i]));
    }
    out
}
