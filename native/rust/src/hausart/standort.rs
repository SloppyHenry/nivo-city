//! Where a house with a shop is one: along the larger streets and at corners. In quiet side
//! streets the same house stands in its home version, a model of its own named like the shop
//! with [`ZUSATZ`]. Only the streets and the place decide, so every start and every machine
//! agree; what the map says about a house ([`Wunsch::art`]) goes first. Models without a home
//! version (bars, clubs, market halls) are shops everywhere. Squares and river banks count like
//! large streets ([`super::lage`]).

use std::collections::{BTreeSet, HashMap};
use std::sync::LazyLock;

use super::lage::{Rund, Wasser, ist_platz};
use super::{DATEI, Wunsch, ohne_ort};

/// End of the name of a home version.
pub const ZUSATZ: &str = "_wohnen";
/// Kinds of `Wunsch::art`.
pub const LADEN: &str = "laden";
pub const WOHNHAUS: &str = "wohnhaus";
/// A street counts for a wall up to this far behind its curb (m).
const NAH: f32 = 13.0;
/// Share of the way to the street that must lead straight away from the wall.
const GERADE: f32 = 0.8;
/// Edge of a cell of the index (m).
const ZELLE: f32 = 32.0;

/// Classes of `StreetGraph.Class` that houses stand at.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Klasse {
    Main,
    Boulevard,
    Collector,
    Grid,
    Residential,
    Lane,
}

/// `StreetGraph.Class.PEDESTRIAN`: as wide as a grid street, houses face it the same way.
const FUSSGAENGER: i32 = 12;

impl Klasse {
    /// From the number in `StreetGraph.Class`; `None` for paths, highways and stairs.
    pub fn aus(nummer: i32) -> Option<Self> {
        use Klasse::*;
        let alle = [Main, Boulevard, Collector, Grid, Residential, Lane];
        if nummer == FUSSGAENGER {
            return Some(Grid);
        }
        usize::try_from(nummer)
            .ok()
            .and_then(|i| alle.get(i).copied())
    }

    /// Half of the roadway (m).
    fn halb(self) -> f32 {
        match self {
            Klasse::Main => 8.0,
            Klasse::Boulevard => 11.0,
            Klasse::Collector => 4.5,
            Klasse::Grid => 4.0,
            Klasse::Residential => 3.0,
            Klasse::Lane => 2.2,
        }
    }

    fn gross(self) -> bool {
        matches!(self, Klasse::Main | Klasse::Boulevard | Klasse::Collector)
    }
}

/// Outside walls of a house on the ground: middle of the wall and the way out of it.
#[derive(Clone, Copy, Debug)]
pub struct Wand {
    pub mitte: [f32; 2],
    pub hinaus: [f32; 2],
}

pub(super) struct Stueck {
    pub(super) a: [f32; 2],
    pub(super) b: [f32; 2],
    pub(super) klasse: Klasse,
    /// Goes around a square.
    pub(super) platz: bool,
}

/// The streets of a map with its squares and its water.
#[derive(Default)]
pub struct Strassen {
    pub(super) stuecke: Vec<Stueck>,
    zellen: HashMap<(i32, i32), Vec<usize>>,
    pub plaetze: Vec<Rund>,
    pub wasser: Wasser,
}

fn zelle(v: f32) -> i32 {
    (v / ZELLE).floor() as i32
}

impl Strassen {
    pub fn dazu(&mut self, klasse: Klasse, name: &str, linie: &[[f32; 2]]) {
        let platz = ist_platz(name);
        let rand = klasse.halb() + NAH;
        for p in linie.windows(2) {
            let (a, b) = (p[0], p[1]);
            let nr = self.stuecke.len();
            self.stuecke.push(Stueck {
                a,
                b,
                klasse,
                platz,
            });
            let bereich = |i: usize| zelle(a[i].min(b[i]) - rand)..=zelle(a[i].max(b[i]) + rand);
            for x in bereich(0) {
                for z in bereich(1) {
                    self.zellen.entry((x, z)).or_default().push(nr);
                }
            }
        }
    }

    /// Street in front of `w`, the one with the nearest curb.
    fn vor(&self, w: Wand) -> Option<&Stueck> {
        let ort = (zelle(w.mitte[0]), zelle(w.mitte[1]));
        let nah = self.zellen.get(&ort)?.iter().map(|&i| &self.stuecke[i]);
        nah.filter_map(|s| s.abstand(w).map(|d| (d - s.klasse.halb(), s)))
            .min_by(|a, b| a.0.total_cmp(&b.0))
            .map(|t| t.1)
    }

    /// Whether a street crosses the way from `p` to `q`.
    pub fn quert(&self, p: [f32; 2], q: [f32; 2]) -> bool {
        let seite = |a: [f32; 2], b: [f32; 2], c: [f32; 2]| {
            (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        };
        let bereich = |i: usize| zelle(p[i].min(q[i]))..=zelle(p[i].max(q[i]));
        (bereich(0).flat_map(|x| bereich(1).map(move |z| (x, z))))
            .filter_map(|ort| self.zellen.get(&ort))
            .flatten()
            .map(|&i| &self.stuecke[i])
            .any(|s| {
                seite(p, q, s.a) * seite(p, q, s.b) < 0.0
                    && seite(s.a, s.b, p) * seite(s.a, s.b, q) < 0.0
            })
    }

    /// Whether a house with its door in `vorn`, side walls `seiten` and back wall `hinten` is a
    /// shop here: at a large street, a square or the water, or at a corner with a street of the
    /// grid in front or a large one beside.
    pub fn laden(&self, vorn: Wand, seiten: [Wand; 2], hinten: Wand) -> bool {
        let strasse = self.vor(vorn);
        if strasse.is_some_and(Stueck::gross)
            || self.plaetze.iter().any(|p| p.vor(vorn))
            || self.wasser.ufer(vorn, hinten, self)
        {
            return true;
        }
        let raster = strasse.is_some_and(|s| s.klasse == Klasse::Grid);
        (seiten.into_iter().filter_map(|w| self.vor(w))).any(|s| s.gross() || raster)
    }
}

impl Stueck {
    fn gross(&self) -> bool {
        self.klasse.gross() || self.platz
    }

    /// Way from the wall to the middle of the street, if it lies in front of that wall.
    fn abstand(&self, w: Wand) -> Option<f32> {
        let sub = |p: [f32; 2], q: [f32; 2]| [p[0] - q[0], p[1] - q[1]];
        let mal = |p: [f32; 2], q: [f32; 2]| p[0] * q[0] + p[1] * q[1];
        let lang = sub(self.b, self.a);
        let t = mal(sub(w.mitte, self.a), lang) / mal(lang, lang).max(1e-6);
        let t = t.clamp(0.0, 1.0);
        let hin = sub([self.a[0] + lang[0] * t, self.a[1] + lang[1] * t], w.mitte);
        let d = mal(hin, hin).sqrt();
        (d <= self.klasse.halb() + NAH && mal(hin, w.hinaus) >= GERADE * d).then_some(d)
    }
}

/// Shops that have a home version, without the end of its name.
static FASSUNGEN: LazyLock<BTreeSet<&'static str>> = LazyLock::new(|| {
    (DATEI.wohnhaeuser.iter())
        .filter_map(|m| m.strip_suffix(ZUSATZ))
        .filter(|m| DATEI.laeden.contains_key(*m))
        .collect()
});

/// Whether the shop `modell` ("group/model") also exists as a home.
pub fn hat_wohnfassung(modell: &str) -> bool {
    FASSUNGEN.contains(ohne_ort(modell))
}

/// The model the map knows: the shop of a home version, any other model itself.
pub fn stamm(modell: &str) -> &str {
    match modell.strip_suffix(ZUSATZ) {
        Some(m) if FASSUNGEN.contains(m) => m,
        _ => modell,
    }
}

/// Model that stands for the map entry `modell`, `laden_hier` as in [`Strassen::laden`].
pub fn fassung(modell: &str, wunsch: &Wunsch, laden_hier: impl FnOnce() -> bool) -> String {
    let basis = stamm(modell);
    let laden = match wunsch.art.as_deref() {
        _ if !hat_wohnfassung(basis) => true,
        Some(LADEN) => true,
        Some(WOHNHAUS) => false,
        _ => laden_hier(),
    };
    if laden {
        basis.to_string()
    } else {
        format!("{basis}{ZUSATZ}")
    }
}
