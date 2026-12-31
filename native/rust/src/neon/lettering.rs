//! Lettering on a dark panel: one line on a sign flat on the wall, a column on both faces of a
//! sign across it.

use super::letters::{CAPITAL, Letters};
use super::plan::{Item, times};
use super::shops::Letter;

type V = [f32; 3];

/// How far the letters stand out of the panel (m).
const OUT: f32 = 0.03;
/// Capitals and gap at the ends as share of the height of a flat sign.
const LINE_HIGH: f32 = 0.46;
const PAD: f32 = 0.22;
/// Column: used share of the height, and the largest letter as share of the width.
const COLUMN_HIGH: f32 = 0.92;
const LETTER_MOST: f32 = 0.8;

/// Letters of `text` for the panel `sign`; `upright`: a column that reads from both sides.
pub fn write(letters: &Letters, sign: &Item, upright: bool, text: &str) -> Vec<Letter> {
    let (wide, high) = (length(sign.x), length(sign.y));
    if !upright {
        let (glyphs, line) = letters.line(text);
        let em = (LINE_HIGH * high / CAPITAL).min((wide - 2.0 * PAD * high) / line.max(0.01));
        let pen = [-line * em * 0.5, -CAPITAL * em * 0.5];
        return (glyphs.iter())
            .map(|g| {
                let q = [pen[0] + g.at[0] * em, pen[1] + g.at[1] * em];
                letter(sign, 1.0, q, g.size.map(|s| s * em), g.uv)
            })
            .collect();
    }
    let (glyphs, rows) = letters.column(text);
    let step = high * COLUMN_HIGH / rows.max(1) as f32;
    let em = step.min(wide * LETTER_MOST);
    let step = step.min(em * 1.25);
    let top = step * (rows as f32 - 1.0) * 0.5;
    [1.0, -1.0]
        .iter()
        .flat_map(|turn| {
            glyphs.iter().map(move |(row, g)| {
                let q = [g.at[0] * em, top - step * *row as f32 + g.at[1] * em];
                letter(sign, *turn, q, g.size.map(|s| s * em), g.uv)
            })
        })
        .collect()
}

/// Letter `q` m right of and above the middle of the face that looks along `turn` times z.
fn letter(sign: &Item, turn: f32, q: [f32; 2], size: [f32; 2], uv: [f32; 4]) -> Letter {
    let right = times(sign.x, turn / length(sign.x));
    let face = times(sign.z, turn / length(sign.z));
    let out = length(sign.z) * 0.5 + OUT;
    let mut at = sign.at;
    for (k, v) in at.iter_mut().enumerate() {
        *v += right[k] * q[0] + face[k] * out;
    }
    at[1] += q[1];
    Letter {
        at,
        x: times(right, size[0]),
        y: [0.0, size[1], 0.0],
        z: face,
        color: sign.color,
        uv,
    }
}

fn length(v: V) -> f32 {
    v.iter().map(|c| c * c).sum::<f32>().sqrt().max(1e-6)
}
