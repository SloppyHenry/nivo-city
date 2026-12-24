//! The shop furniture `moeblierung.rs` works with: outline, boards and compartments.

use super::auslage::gedreht;
use super::plan::{Fach, Moebel};

/// Width of a shelf unit.
pub const REGAL_B: f64 = 1.25;
pub const REGAL_T: f64 = 0.42;
/// Free floor in front of anything one shops at.
pub const GANG: f64 = 1.05;

const WAND: [f64; 4] = [0.14, 0.58, 1.02, 1.46];
const INSEL: [f64; 3] = [0.14, 0.58, 1.02];
const BRETT: f64 = 0.03;

/// A kind of furniture: name, width, depth, height, boards and how goods lie on them.
#[derive(Clone, Copy, Debug)]
pub struct Bau {
    pub form: &'static str,
    pub b: f64,
    pub t: f64,
    pub h: f64,
    pub boeden: &'static [f64],
    pub art: &'static str,
    /// Compartments side by side.
    pub je_boden: usize,
}

pub const WANDREGAL: Bau = Bau {
    form: "regal",
    b: REGAL_B,
    t: REGAL_T,
    h: 1.95,
    boeden: &WAND,
    art: "fach",
    je_boden: 2,
};
pub const KUEHLREGAL: Bau = Bau {
    form: "kuehl",
    ..WANDREGAL
};
pub const INSELREGAL: Bau = Bau {
    form: "insel",
    h: 1.45,
    boeden: &INSEL,
    ..WANDREGAL
};
/// Tilted crates for fruit, vegetables and bread rolls.
pub const AUSLAGE: Bau = Bau {
    form: "auslage",
    b: REGAL_B,
    t: 0.75,
    h: 1.0,
    boeden: &[0.72],
    art: "schuette",
    je_boden: 3,
};
/// Counter with goods under glass.
pub const THEKE: Bau = Bau {
    form: "theke",
    b: 1.0,
    t: 0.6,
    h: 1.15,
    boeden: &[0.82],
    art: "flach",
    je_boden: 2,
};
pub const STANGE: Bau = Bau {
    form: "stange",
    b: REGAL_B,
    t: 0.6,
    h: 1.6,
    boeden: &[1.55],
    art: "stange",
    je_boden: 2,
};
pub const TISCH: Bau = Bau {
    form: "tisch",
    b: 1.4,
    t: 0.7,
    h: 0.8,
    boeden: &[0.8],
    art: "fach",
    je_boden: 2,
};

/// The furniture `bau` at (x, z) facing `grad`.
pub fn moebel(bau: &Bau, x: f64, z: f64, grad: f64) -> Moebel {
    Moebel {
        form: bau.form.into(),
        x,
        z,
        grad,
        b: bau.b,
        t: bau.t,
        h: bau.h,
        boeden: bau.boeden.to_vec(),
    }
}

/// Its compartments, still without ware: column by column from the bottom up, so goods that
/// follow each other stand above each other. `y0` is the floor of the house.
pub fn faecher(bau: &Bau, m: &Moebel, y0: f64) -> Vec<Fach> {
    let breite = bau.b / bau.je_boden as f64;
    let mut out = Vec::new();
    for spalte in 0..bau.je_boden {
        let lx = -bau.b * 0.5 + (spalte as f64 + 0.5) * breite;
        for (i, y) in bau.boeden.iter().enumerate() {
            let oben = bau.boeden.get(i + 1).copied().unwrap_or(y + 0.44);
            let (x, z) = gedreht(m.x, m.z, m.grad, lx, 0.0);
            out.push(Fach {
                x,
                y: y0 + y,
                z,
                grad: m.grad,
                breite: breite - 0.06,
                tiefe: bau.t - 0.08,
                hoehe: oben - y - BRETT,
                art: bau.art.into(),
                neig: if bau.art == "schuette" { 14.0 } else { 0.0 },
                ware: String::new(),
                bedient: false,
                platz: 0,
            });
        }
    }
    out
}
