//! Places where houses count as if they stood at a large street: around squares and in the last
//! row before a river, a harbour or the sea.

use super::standort::{Strassen, Wand};

/// Rivers narrower than this are brooks and draw no guests (m).
const FLUSS_BREIT: f32 = 20.0;
/// Water that close in front of the door counts, over a quay street too (m).
const UFER_VORN: f32 = 45.0;
/// Behind a house the green bank up to the water may be this wide (m).
const UFER_HINTEN: f32 = 110.0;
/// Steps in which a wall looks for water (m).
const SCHRITT: f32 = 4.0;
/// A house stands at a square up to this far behind its edge (m).
const PLATZ_NAH: f32 = 20.0;

/// Ends of names that make a street a square.
const PLATZ: [&str; 6] = ["platz", "markt", "platte", "square", "plaza", "piazza"];
/// Ends that look the same but are turning, parking or sports grounds.
const KEIN_PLATZ: [&str; 6] = [
    "wendeplatz",
    "parkplatz",
    "sportplatz",
    "spielplatz",
    "bolzplatz",
    "supermarkt",
];

/// Whether the name of a street says that it goes around a square.
pub fn ist_platz(name: &str) -> bool {
    let name = name.trim().to_lowercase();
    PLATZ.iter().any(|e| name.ends_with(e)) && !KEIN_PLATZ.iter().any(|e| name.ends_with(e))
}

/// A drawn square or roundabout.
pub struct Rund {
    pub mitte: [f32; 2],
    pub radius: f32,
}

impl Rund {
    /// Whether the wall `w` stands at the edge and looks at the square.
    pub fn vor(&self, w: Wand) -> bool {
        let hin = [self.mitte[0] - w.mitte[0], self.mitte[1] - w.mitte[1]];
        let d = hin[0].hypot(hin[1]);
        let blick = hin[0] * w.hinaus[0] + hin[1] * w.hinaus[1];
        d <= self.radius + PLATZ_NAH && blick >= 0.5 * d
    }
}

/// Cells of the map with open water.
#[derive(Default)]
pub struct Wasser {
    nass: Vec<bool>,
    breite: usize,
    ursprung: [f32; 2],
    zelle: f32,
}

impl Wasser {
    /// `zellen` = 1 for water, row by row; an unusable grid has no water.
    pub fn neu(zellen: &[u8], breite: usize, ursprung: [f32; 2], zelle: f32) -> Self {
        if breite == 0 || zelle <= 0.0 {
            return Self::default();
        }
        Self {
            nass: zellen.iter().map(|z| *z != 0).collect(),
            breite,
            ursprung,
            zelle,
        }
    }

    fn stelle(&self, p: [f32; 2]) -> Option<usize> {
        let [x, z] = [0, 1].map(|i| ((p[i] - self.ursprung[i]) / self.zelle).floor());
        let innen = self.zelle > 0.0 && x >= 0.0 && z >= 0.0 && x < self.breite as f32;
        let nr = innen.then(|| z as usize * self.breite + x as usize)?;
        (nr < self.nass.len()).then_some(nr)
    }

    /// Whether there is water at `p`.
    pub fn nass(&self, p: [f32; 2]) -> bool {
        self.stelle(p).is_some_and(|nr| self.nass[nr])
    }

    /// Middle of every cell with water.
    pub fn nasse(&self) -> impl Iterator<Item = [f32; 2]> + '_ {
        let nummern = (0..self.nass.len()).filter(|&nr| self.nass[nr]);
        nummern.map(|nr| {
            let ort = [nr % self.breite, nr / self.breite];
            [0, 1].map(|i| self.ursprung[i] + (ort[i] as f32 + 0.5) * self.zelle)
        })
    }

    /// Adds a river: points of x, z and width.
    pub fn fluss(&mut self, punkte: &[[f32; 3]]) {
        let halbe = self.zelle * 0.5;
        for p in punkte.windows(2).filter(|p| p[0][2] >= FLUSS_BREIT) {
            let (a, b) = (p[0], p[1]);
            let lang = (b[0] - a[0]).hypot(b[1] - a[1]);
            let schritte = (lang / halbe.max(0.5)).ceil().max(1.0) as usize;
            for i in 0..=schritte {
                let t = i as f32 / schritte as f32;
                self.scheibe([0, 1].map(|k| a[k] + (b[k] - a[k]) * t), a[2] * 0.5);
            }
        }
    }

    fn scheibe(&mut self, m: [f32; 2], r: f32) {
        let n = (r / self.zelle).ceil() as i32;
        for (i, k) in (-n..=n).flat_map(|i| (-n..=n).map(move |k| (i, k))) {
            let d = [i as f32 * self.zelle, k as f32 * self.zelle];
            if d[0].hypot(d[1]) > r {
                continue;
            }
            if let Some(nr) = self.stelle([m[0] + d[0], m[1] + d[1]]) {
                self.nass[nr] = true;
            }
        }
    }

    /// First water straight ahead of the wall `w` within `weit` m.
    fn vor(&self, w: Wand, weit: f32) -> Option<[f32; 2]> {
        (1..=(weit / SCHRITT) as i32)
            .map(|i| [0, 1].map(|k| w.mitte[k] + w.hinaus[k] * SCHRITT * i as f32))
            .find(|p| self.nass(*p))
    }

    /// Whether a house with its door in `vorn` and the wall `hinten` is in the first row at the
    /// water: close in front of it, or behind it with no street of `strassen` in between.
    pub fn ufer(&self, vorn: Wand, hinten: Wand, strassen: &Strassen) -> bool {
        self.vor(vorn, UFER_VORN).is_some()
            || (self.vor(hinten, UFER_HINTEN)).is_some_and(|p| !strassen.quert(hinten.mitte, p))
    }
}
