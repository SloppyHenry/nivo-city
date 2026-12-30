//! A house model as the window check sees it: walls, rooms and furniture as ray targets,
//! the panes as sample cells, storeys and rooms from the metadata.

use std::collections::{BTreeMap, BTreeSet};

use serde_json::{Map, Value};

use super::glb::{self, Modell};
use super::strahl::Baum;
use super::{OBEN, V3, dot, kreuz, norm, plus};

/// Edge of a sample cell on a pane (m).
pub const ZELLE: f64 = 0.125;
/// Parts a wall face belongs to.
pub const AUSSEN: u8 = 0;
pub const INNEN: u8 = 1;
pub const MOEBEL: u8 = 2;
/// The colour of a face is stored above its part.
const FARBE: u8 = 4;
/// Far stages, snow, lettering, lamps and moving leaves are no part of a wall.
const OHNE: [&str; 18] = [
    // Dark plates behind unlit panes: part of the city shell, gone when the figure is inside.
    "_blenden",
    "_fern",
    "_mitte",
    "_schnee",
    "_licht",
    "_schrift",
    "_kabine",
    "lifttuer",
    "liftanzeige",
    "liftruf",
    "blinklicht",
    "eingang_fein",
    "kopie",
    "_tuer_",
    "_tor_",
    "_torfluegel_",
    "_klappe_",
    "_griff_",
];

#[derive(Clone, Debug, PartialEq)]
pub struct Raum {
    pub etage: usize,
    pub typ: String,
    /// Apartment or hotel room it belongs to ("" = none).
    pub einheit: String,
    /// x0, z0, x1, z1.
    pub rect: [f64; 4],
    pub boden: f64,
    /// Clear height, if the house names it (`hoehe_m`).
    pub hoehe: Option<f64>,
    /// Only a bay of a room listed before.
    pub nische: bool,
}

/// All pane cells in one plane.
pub struct Ebene {
    pub n: V3,
    pub ab: f64,
    pub zellen: BTreeSet<(i32, i32)>,
}

#[derive(Default)]
pub struct Haus {
    pub extras: Map<String, Value>,
    pub raeume: Vec<Raum>,
    /// Floor heights (m), ascending; index = storey.
    pub boeden: Vec<f64>,
    pub ebenen: Vec<Ebene>,
    fest: Baum,
    glas: Baum,
}

/// Direction to the right on a wall with the outward normal `n`.
pub fn quer(n: V3) -> V3 {
    kreuz(OBEN, n)
}

impl Haus {
    pub fn aus_datei(bytes: &[u8]) -> Result<Haus, String> {
        Ok(Haus::aus_modell(glb::lesen(bytes)?))
    }

    fn aus_modell(m: Modell) -> Haus {
        let name = hausname(&m).to_string();
        let mut fest = Vec::new();
        let mut glas = Vec::new();
        for t in &m.teile {
            // "buero_mittel" is no middle stage and "koblenzer_tor" no gate leaf.
            let kurz = t.name.strip_prefix(&name).unwrap_or(&t.name);
            if OHNE.iter().any(|o| kurz.contains(o)) {
                continue;
            }
            let teil = if kurz.ends_with("_innen") {
                INNEN
            } else if kurz.contains("_moebel") {
                MOEBEL
            } else {
                AUSSEN
            };
            if t.material.contains("glas") {
                glas.extend_from_slice(&t.dreiecke);
            } else {
                let teil = teil + FARBE * farbe(&t.material);
                fest.extend(t.dreiecke.iter().map(|d| (*d, teil)));
            }
        }
        Haus::neu(m.extras, &fest, &glas)
    }

    pub fn neu(extras: Map<String, Value>, fest: &[([V3; 3], u8)], glas: &[[V3; 3]]) -> Haus {
        let mut out = Haus {
            ebenen: ebenen(glas),
            fest: Baum::neu(fest),
            glas: Baum::neu(&glas.iter().map(|d| (*d, 0)).collect::<Vec<_>>()),
            extras,
            ..Haus::default()
        };
        out.raeume_lesen();
        out
    }

    /// Nearest wall, room or furniture face within `weit`: distance (infinite = none) and part.
    pub fn wand(&self, von: V3, weg: V3, weit: f64) -> (f64, u8) {
        self.fest
            .treffer(von, weg, weit)
            .map_or((f64::INFINITY, AUSSEN), |(t, teil)| (t, teil % FARBE))
    }

    /// Nearest face like [`Haus::wand`], with its colour: 0 light, 1 dark, 2 wood.
    pub fn farbe(&self, von: V3, weg: V3, weit: f64) -> Option<(f64, u8)> {
        let (t, teil) = self.fest.treffer(von, weg, weit)?;
        Some((t, teil / FARBE))
    }

    pub fn scheibe(&self, von: V3, weg: V3, weit: f64) -> f64 {
        self.glas
            .treffer(von, weg, weit)
            .map_or(f64::INFINITY, |t| t.0)
    }

    /// Does a look from `p` (in front of a face with normal `n`) reach the open air?
    pub fn im_freien(&self, p: V3, n: V3) -> bool {
        let s = quer(n);
        [
            n,
            plus(n, s, 0.7),
            plus(n, s, -0.7),
            plus(n, OBEN, 0.6),
            plus(n, OBEN, -0.3),
            [n[0] * 0.4, n[1] * 0.4 + 1.0, n[2] * 0.4],
        ]
        .into_iter()
        .map(norm)
        .any(|w| !self.fest.versperrt(p, w) && !self.glas.versperrt(p, w))
    }

    /// Room from the metadata around `p`, each grown by `rand`.
    pub fn raum(&self, p: V3, rand: f64) -> Option<&Raum> {
        let etage = self.etage(p[1]);
        self.raeume.iter().find(|r| {
            let [x0, z0, x1, z1] = r.rect;
            r.etage == etage
                && (x0 - rand..x1 + rand).contains(&p[0])
                && (z0 - rand..z1 + rand).contains(&p[2])
        })
    }

    /// Room of a storey below that reaches up to `p`: a hall over two storeys, or a roof light
    /// that is open down into its room.
    pub fn hoher_raum(&self, p: V3) -> Option<&Raum> {
        self.raeume.iter().find(|r| {
            let [x0, z0, x1, z1] = r.rect;
            let decke = r.boden + r.hoehe.unwrap_or(0.0);
            r.hoehe.is_some()
                && p[1] >= r.boden
                && (x0..x1).contains(&p[0])
                && (z0..z1).contains(&p[2])
                && (p[1] < decke
                    || self.wand(p, [0.0, -1.0, 0.0], p[1] - decke + 0.3).0 > p[1] - decke + 0.25)
        })
    }

    pub fn etage(&self, y: f64) -> usize {
        self.boeden.iter().rposition(|b| y >= b - 0.13).unwrap_or(0)
    }

    /// A metadata field that is a list, stored as JSON text or as it is.
    pub fn liste(&self, feld: &str) -> Vec<Value> {
        match self.extras.get(feld) {
            Some(Value::String(s)) => serde_json::from_str(s).unwrap_or_default(),
            Some(Value::Array(a)) => a.clone(),
            _ => Vec::new(),
        }
    }

    fn raeume_lesen(&mut self) {
        let mut tief: BTreeMap<i64, f64> = BTreeMap::new();
        let mut roh = Vec::new();
        for d in self.liste("raeume") {
            let paar = |k: &str| Some((d[k][0].as_f64()?, d[k][1].as_f64()?));
            let (Some(x), Some(y)) = (paar("x"), paar("y")) else {
                continue;
            };
            let etage = d["etage"].as_f64().unwrap_or(0.0) as i64;
            let boden = d["boden_z"].as_f64().unwrap_or(0.25);
            let text = |k: &str| d[k].as_str().unwrap_or("").to_string();
            let raum = Raum {
                etage: 0,
                typ: text("typ"),
                einheit: text("einheit"),
                rect: [x.0.min(x.1), -y.0.max(y.1), x.0.max(x.1), -y.0.min(y.1)],
                boden,
                hoehe: d["hoehe_m"].as_f64(),
                nische: d["nische"].as_bool().unwrap_or(false),
            };
            roh.push((etage, raum));
            let t = tief.entry(etage).or_insert(boden);
            *t = t.min(boden);
        }
        // Cellars count as storey 0 and up.
        let folge: Vec<i64> = tief.keys().copied().collect();
        for (etage, mut r) in roh {
            r.etage = folge.iter().position(|e| *e == etage).unwrap_or(0);
            self.raeume.push(r);
        }
        self.boeden = tief.into_values().collect();
        if self.boeden.is_empty() {
            let zahl = |k: &str| self.extras.get(k).and_then(Value::as_f64);
            let hoehe = zahl("etagenhoehe_m").or(zahl("geschoss_hoehe_m"));
            let hoehe = hoehe.unwrap_or(3.0).max(2.0);
            let etagen = zahl("etagen").or(zahl("geschosse")).unwrap_or(1.0);
            let etagen = etagen.clamp(1.0, 300.0) as usize;
            self.boeden = (0..etagen).map(|i| 0.25 + i as f64 * hoehe).collect();
        }
    }
}

/// Sorts a material into light, dark and wood by the colour in its name (`vx_5a3a24`).
fn farbe(material: &str) -> u8 {
    let hex = material.rsplit('_').next().unwrap_or("");
    let Ok(rgb) = u32::from_str_radix(hex, 16) else {
        return 0;
    };
    let [r, g, b] = [16, 8, 0].map(|s| f64::from(rgb >> s & 255) / 255.0);
    let (hell, satt) = (r.max(g).max(b), r - b);
    if satt > 0.35 * hell && r >= g {
        2
    } else {
        u8::from(hell < 0.6)
    }
}

/// Name all parts of the house begin with.
fn hausname(m: &Modell) -> &str {
    m.teile
        .iter()
        .find_map(|t| t.name.strip_suffix("_aussen"))
        .or_else(|| m.teile.iter().map(|t| t.name.as_str()).min())
        .unwrap_or("")
}

/// Sorts the pane triangles into planes and marks their cells (lying panes are roof lights
/// and left out).
fn ebenen(glas: &[[V3; 3]]) -> Vec<Ebene> {
    let mut platz: BTreeMap<[i64; 3], usize> = BTreeMap::new();
    let mut out: Vec<Ebene> = Vec::new();
    for [a, b, c] in glas {
        let kante = |p: &V3| plus(*p, *a, -1.0);
        let n = norm(kreuz(kante(b), kante(c)));
        if n[1].abs() > 0.5 || dot(n, n) < 0.25 {
            continue;
        }
        let n = norm([n[0], 0.0, n[2]]);
        let ab = dot(n, *a);
        let runden = |v: f64, s: f64| (v / s).round() as i64;
        let key = [runden(n[0], 0.01), runden(n[2], 0.01), runden(ab, 0.05)];
        let i = *platz.entry(key).or_insert_with(|| {
            out.push(Ebene {
                n,
                ab,
                zellen: BTreeSet::new(),
            });
            out.len() - 1
        });
        let u = quer(n);
        let tri = [a, b, c].map(|p| [dot(u, *p), p[1]]);
        zellen(&tri, &mut out[i].zellen);
    }
    out
}

fn zellen(tri: &[[f64; 2]; 3], out: &mut BTreeSet<(i32, i32)>) {
    let grenze = |k: usize| {
        let [a, b, c] = tri.map(|p| p[k] / ZELLE);
        (
            a.min(b).min(c).floor() as i32,
            a.max(b).max(c).ceil() as i32,
        )
    };
    let ((x0, x1), (y0, y1)) = (grenze(0), grenze(1));
    for i in x0..x1 {
        for k in y0..y1 {
            let p = [(f64::from(i) + 0.5) * ZELLE, (f64::from(k) + 0.5) * ZELLE];
            let seite = |a: usize, b: usize| {
                let (a, b) = (tri[a], tri[b]);
                (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]) > 0.0
            };
            if seite(0, 1) == seite(1, 2) && seite(1, 2) == seite(2, 0) {
                out.insert((i, k));
            }
        }
    }
}
