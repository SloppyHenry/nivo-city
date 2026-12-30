//! Straight stretches of streets: a name is written along one of them.

use super::strokes::{dist, unit};
use crate::plan_geo::P;

/// A stretch ends where the street has turned this far from its start (cosine, about 14°).
const STRAIGHT: f32 = 0.97;

/// Stretches of at least `least` m: (line, x0, z0, x1, z1).
pub fn straights(lines: &[Vec<P>], least: f32) -> Vec<f32> {
    let mut out = Vec::new();
    for (i, l) in lines.iter().enumerate() {
        let mut from = 0;
        for k in 1..l.len() {
            let start = unit(l[from], l[from + 1]);
            let ends = l.get(k + 1).is_none_or(|next| {
                let d = unit(l[k], *next);
                d[0] * start[0] + d[1] * start[1] < STRAIGHT
            });
            if ends {
                if dist(l[from], l[k]) >= least {
                    out.extend([i as f32, l[from][0], l[from][1], l[k][0], l[k][1]]);
                }
                from = k;
            }
        }
    }
    out
}
