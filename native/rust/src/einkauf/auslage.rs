//! How the pieces of a ware stand in their compartment.

use super::plan::Fach;
use super::{Masse, masse};

/// Most pieces drawn and stocked per compartment.
pub const MAX_STUECK: usize = 12;
/// Air between two pieces (m).
const LUFT: f64 = 0.012;
/// Clothes on a rail stand this far apart (m).
const BUEGEL: f64 = 0.085;
const MAX_REIHEN: usize = 3;

/// Where one piece stands: position in the model's frame and turn (degrees).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Lage {
    pub x: f64,
    pub y: f64,
    pub z: f64,
    pub grad: f64,
}

/// The point (`lx` to the right, `lz` to the back) of something at (x, z) that faces `grad`.
pub fn gedreht(x: f64, z: f64, grad: f64, lx: f64, lz: f64) -> (f64, f64) {
    let (s, c) = grad.to_radians().sin_cos();
    (x + c * lx + s * lz, z - s * lx + c * lz)
}

fn anzahl(platz: f64, stueck: f64) -> usize {
    (((platz + LUFT) / (stueck + LUFT)).floor() as usize).max(1)
}

/// All places of the compartment. The last one is taken first: front row, top piece.
pub fn lagen(f: &Fach) -> Vec<Lage> {
    let m = masse(&f.ware);
    match f.art.as_str() {
        "schau" | "puppe" => vec![lage(f, 0.0, 0.0, 0.0, 0.0)],
        "stange" => stange(f),
        "haken" => (0..4)
            .rev()
            .map(|i| {
                lage(
                    f,
                    0.0,
                    0.0,
                    f64::from(i) * (m.t + LUFT) - f.tiefe * 0.5,
                    0.0,
                )
            })
            .collect(),
        "flach" => raster(f, &m, 1),
        art => {
            let hoch = anzahl(f.hoehe, m.h).min(m.stapel.max(1));
            let mut out = raster(f, &m, hoch);
            if art == "schuette" {
                for (i, l) in out.iter_mut().enumerate() {
                    l.grad += [0.0, 23.0, -17.0, 41.0, -34.0][i % 5];
                }
            }
            out
        }
    }
}

fn lage(f: &Fach, lx: f64, ly: f64, lz: f64, grad: f64) -> Lage {
    let (x, z) = gedreht(f.x, f.z, f.grad, lx, lz);
    // A tilted board is higher at the back.
    let y = f.y + ly + lz * f.neig.to_radians().tan();
    Lage {
        x,
        y,
        z,
        grad: f.grad + grad,
    }
}

/// Clothes across the rail.
fn stange(f: &Fach) -> Vec<Lage> {
    let n = anzahl(f.breite, BUEGEL).min(5);
    let start = -(n as f64 - 1.0) * 0.5 * BUEGEL;
    (0..n)
        .map(|i| lage(f, start + i as f64 * BUEGEL, 0.0, 0.0, 90.0))
        .collect()
}

/// Rows from the front edge to the back, columns centred, `hoch` on top of each other.
fn raster(f: &Fach, m: &Masse, hoch: usize) -> Vec<Lage> {
    let spalten = anzahl(f.breite, m.b);
    let reihen = anzahl(f.tiefe, m.t).min(MAX_REIHEN);
    let hoch = hoch.min((MAX_STUECK / spalten).max(1));
    let links = -(spalten as f64 - 1.0) * 0.5 * (m.b + LUFT);
    let mut out = Vec::new();
    for r in 0..reihen {
        if r > 0 && out.len() + spalten * hoch > MAX_STUECK {
            break;
        }
        let lz = -f.tiefe * 0.5 + (r as f64 + 0.5) * m.t + r as f64 * LUFT;
        for h in (0..hoch).rev() {
            for s in 0..spalten {
                let lx = links + s as f64 * (m.b + LUFT);
                out.push(lage(f, lx, h as f64 * m.h, lz, 0.0));
            }
        }
    }
    // Front row and top pieces last: they are taken first.
    out.reverse();
    out
}
