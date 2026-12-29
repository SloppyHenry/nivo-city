//! Which street a sign at the roadside belongs to: the one it stands beside and points along.

use super::strokes::unit;
use crate::plan_geo::P;

/// Beyond this distance no street is meant (m).
const REACH: f32 = 60.0;
/// A street across the plate counts as so much further away (m); signs stand at corners.
const ACROSS: f32 = 25.0;

fn to_segment(p: P, a: P, b: P) -> f32 {
    let d = [b[0] - a[0], b[1] - a[1]];
    let l = (d[0] * d[0] + d[1] * d[1]).max(1e-9);
    let t = (((p[0] - a[0]) * d[0] + (p[1] - a[1]) * d[1]) / l).clamp(0.0, 1.0);
    (p[0] - a[0] - d[0] * t).hypot(p[1] - a[1] - d[1] * t)
}

/// Line for every sign (x, z and direction of its plate), -1 without one near by.
pub fn beside(lines: &[Vec<P>], signs: &[[f32; 4]]) -> Vec<i32> {
    let boxes: Vec<[f32; 4]> = lines
        .iter()
        .map(|l| {
            let first = [f32::MAX, f32::MAX, f32::MIN, f32::MIN];
            l.iter().fold(first, |b, p| {
                [
                    b[0].min(p[0]),
                    b[1].min(p[1]),
                    b[2].max(p[0]),
                    b[3].max(p[1]),
                ]
            })
        })
        .collect();
    let find = |s: &[f32; 4]| {
        let (p, along) = ([s[0], s[1]], unit([0.0, 0.0], [s[2], s[3]]));
        let mut best = (REACH, -1);
        for (i, l) in lines.iter().enumerate() {
            let b = boxes[i];
            let out_x = (b[0] - p[0]).max(p[0] - b[2]);
            let out_z = (b[1] - p[1]).max(p[1] - b[3]);
            if out_x.max(out_z) >= best.0 {
                continue;
            }
            for w in l.windows(2) {
                let d = unit(w[0], w[1]);
                let turned = 1.0 - (d[0] * along[0] + d[1] * along[1]).abs();
                let far = to_segment(p, w[0], w[1]) + ACROSS * turned;
                if far < best.0 {
                    best = (far, i as i32);
                }
            }
        }
        best.1
    };
    signs.iter().map(find).collect()
}
