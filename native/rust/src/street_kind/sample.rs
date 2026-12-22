//! Samples of a street line against terrain and water, and the check of the clearance over
//! water. No Godot types, so the map server compiles this file as well.

use super::classify::{SAMPLE, Sample};
use crate::street_profile::field::{Field, WATER_CLEAR};

/// Shortfalls up to this height count as met: the check samples straight chords between
/// profile points, which sag a little below a lifted hump near the banks.
pub const WATER_TOL: f32 = 0.5;

/// Station and missing height of the place lowest below the water clearance (beyond
/// [`WATER_TOL`]).
pub fn lowest_over_water(samples: &[Sample]) -> Option<(f32, f32)> {
    samples
        .iter()
        .filter_map(|p| p.water.map(|w| (p.s, w + WATER_CLEAR - p.road)))
        .filter(|(_, miss)| *miss > WATER_TOL)
        .max_by(|a, b| a.1.total_cmp(&b.1))
}

/// Samples every [`SAMPLE`] m along the line (and at its end) with road, ground and water.
pub fn samples(field: &Field, pts: &[[f32; 3]]) -> Vec<Sample> {
    let mut out = Vec::new();
    let mut acc = 0.0f32;
    let mut next = 0.0f32;
    for w in pts.windows(2) {
        let (a, b) = (w[0], w[1]);
        let len = ((b[0] - a[0]).powi(2) + (b[2] - a[2]).powi(2)).sqrt();
        while next <= acc + len && len > 1e-6 {
            let t = (next - acc) / len;
            out.push(sample(field, next, lerp3(a, b, t)));
            next += SAMPLE;
        }
        acc += len;
    }
    if let Some(last) = pts.last()
        && out.last().is_none_or(|p| acc - p.s > 1e-3)
    {
        out.push(sample(field, acc, *last));
    }
    out
}

fn sample(field: &Field, s: f32, p: [f32; 3]) -> Sample {
    Sample {
        s,
        road: p[1],
        ground: field.height(p[0], p[2]),
        water: field.water_level(p[0], p[2]),
    }
}

fn lerp3(a: [f32; 3], b: [f32; 3], t: f32) -> [f32; 3] {
    [
        a[0] + (b[0] - a[0]) * t,
        a[1] + (b[1] - a[1]) * t,
        a[2] + (b[2] - a[2]) * t,
    ]
}
