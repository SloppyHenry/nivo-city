//! Profile of a street the player raised or lowered: it runs evenly from one clicked
//! height to the next instead of following the terrain, so a bridge does not sag back to
//! the ground and a tunnel does not surface between two points.
//!
//! The grade starts and ends at zero and changes linearly over a transition at both ends
//! (parabolic rounding), so pieces built one after the other join without a kink.

use super::line::{MARGIN, STEP, length, point_at};

/// Longest share of the line one transition may take.
const MAX_SHARE: f32 = 1.0 / 3.0;

/// Points (x, y, z) along `pts` from height `ya` to `yb`. `limit` is the grade limit of the
/// class, `round` the wanted transition length in m; it shrinks where the ramp would get
/// too steep. A ramp too short even without it stays straight (the caller sees the grade).
pub fn straight(pts: &[[f32; 2]], ya: f32, yb: f32, limit: f32, round: f32) -> Vec<[f32; 3]> {
    let total = length(pts);
    if pts.len() < 2 || total < 1e-3 {
        return pts.iter().map(|p| [p[0], ya, p[1]]).collect();
    }
    let rise = yb - ya;
    let shortest = rise.abs() / (limit * MARGIN).max(1e-4);
    let r = round.min(total * MAX_SHARE).min(total - shortest).max(0.0);
    let mut stations: Vec<f32> = Vec::new();
    let mut acc = 0.0;
    for w in pts.windows(2) {
        stations.push(acc);
        acc += super::line::dist(w[0], w[1]);
    }
    stations.push(total);
    let corners = stations.clone();
    if rise.abs() > 1e-3 {
        let n = (total / STEP).ceil() as usize;
        stations.extend((1..n).map(|i| total * i as f32 / n as f32));
        stations.sort_by(f32::total_cmp);
        // A sample next to a vertex would only make a sliver; the vertex stays.
        stations.retain(|s| corners.iter().all(|c| s == c || (s - c).abs() > 0.05));
    }
    stations.dedup();
    stations
        .iter()
        .map(|&s| {
            let p = point_at(pts, s);
            [p[0], ya + rise * share(s, total, r), p[1]]
        })
        .collect()
}

/// Share of the rise reached at `s` of `total` with transitions of length `r`.
fn share(s: f32, total: f32, r: f32) -> f32 {
    let g = 1.0 / (total - r);
    if s < r {
        g * s * s / (2.0 * r)
    } else if s > total - r {
        1.0 - g * (total - s).powi(2) / (2.0 * r)
    } else {
        g * (s - 0.5 * r)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn grades(l: &[[f32; 3]]) -> Vec<f32> {
        l.windows(2)
            .map(|w| (w[1][1] - w[0][1]) / (w[1][0] - w[0][0]))
            .collect()
    }

    #[test]
    fn level_piece_keeps_its_height() {
        let l = straight(&[[0.0, 0.0], [160.0, 0.0]], 10.0, 10.0, 0.08, 20.0);
        assert!(l.iter().all(|p| (p[1] - 10.0).abs() < 1e-4));
    }

    #[test]
    fn ramp_is_even_rounded_and_within_the_limit() {
        let l = straight(&[[0.0, 0.0], [160.0, 0.0]], 0.0, 10.0, 0.08, 20.0);
        let g = grades(&l);
        assert!((l[0][1]).abs() < 1e-4 && (l[l.len() - 1][1] - 10.0).abs() < 1e-3);
        assert!(g.iter().all(|v| *v > 0.0 && *v <= 0.08), "{g:?}");
        assert!(g[0] < 0.02 && g[g.len() - 1] < 0.02, "no kink at the ends");
    }

    #[test]
    fn short_ramp_shows_its_real_grade() {
        let l = straight(&[[0.0, 0.0], [50.0, 0.0]], 0.0, -10.0, 0.08, 20.0);
        assert!(grades(&l).iter().all(|v| (*v + 0.2).abs() < 1e-3));
    }

    #[test]
    fn vertices_stay() {
        let l = straight(
            &[[0.0, 0.0], [33.3, 0.0], [33.3, 70.0]],
            0.0,
            4.0,
            0.08,
            20.0,
        );
        assert!(
            l.iter()
                .any(|p| (p[0] - 33.3).abs() < 1e-3 && p[2].abs() < 1e-3)
        );
    }
}
