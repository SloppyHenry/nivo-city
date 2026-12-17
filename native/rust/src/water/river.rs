//! River line: smooth the clicked points, resample them, orient them downhill and give every
//! point a water level that never rises along the flow.

use super::grid::{Grid, lerp};

/// Water level below the lowest ground of the cross-section in m.
pub const FREEBOARD: f32 = 0.5;
/// Sea level (`TerrainTileMesher.WATER_LEVEL`): a river never sinks below it.
pub const SEA: f32 = -0.4;
/// From this gradient on the level is stepped into pools and small falls.
pub const STEEP: f32 = 0.06;
/// Height of one step in m.
pub const STEP_H: f32 = 1.0;
/// Number of points over which the river widens at its source.
const SPRING: usize = 3;

/// One support point: position, width, depth below the level, water level.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct RiverPoint {
    pub x: f32,
    pub z: f32,
    pub width: f32,
    pub depth: f32,
    pub level: f32,
}

/// Builds the river through `clicked` (xz) with constant `width` and `depth`, sampled
/// every `step` m. The result flows from the higher to the lower end.
pub fn build(
    grid: &Grid,
    clicked: &[(f32, f32)],
    width: f32,
    depth: f32,
    step: f32,
) -> Vec<RiverPoint> {
    if clicked.len() < 2 || !grid.valid() {
        return Vec::new();
    }
    let mut line = resample(&smooth(clicked, step * 0.5), step.max(1.0));
    let half = width * 0.5;
    let ground = |p: &(f32, f32), q: (f32, f32)| -> f32 {
        let (nx, nz) = (-q.1 * half, q.0 * half);
        grid.height_at(p.0, p.1)
            .min(grid.height_at(p.0 + nx, p.1 + nz))
            .min(grid.height_at(p.0 - nx, p.1 - nz))
    };
    let mut g: Vec<f32> = (0..line.len())
        .map(|i| ground(&line[i], tangent(&line, i)))
        .collect();
    if g[g.len() - 1] > g[0] {
        line.reverse();
        g.reverse();
    }
    let mut levels: Vec<f32> = g.iter().map(|h| h - FREEBOARD).collect();
    monotone(&mut levels);
    terrace(&mut levels, step);
    line.iter()
        .zip(levels)
        .enumerate()
        .map(|(i, (p, level))| {
            let k = ((i as f32 + 1.0) / (SPRING as f32 + 1.0)).min(1.0);
            RiverPoint {
                x: p.0,
                z: p.1,
                width: width * lerp(0.5, 1.0, k),
                depth: depth * lerp(0.6, 1.0, k),
                level,
            }
        })
        .collect()
}

/// Running minimum, never below sea level: the level only falls along the river.
pub fn monotone(levels: &mut [f32]) {
    let mut low = f32::INFINITY;
    for l in levels.iter_mut() {
        low = low.min(*l);
        *l = low.max(SEA);
    }
}

/// Steep stretches become pools with small falls (floor to [`STEP_H`]); still monotone.
pub fn terrace(levels: &mut [f32], step: f32) {
    let n = levels.len();
    if n < 3 {
        return;
    }
    let src = levels.to_vec();
    for i in 0..n {
        let a = src[i.saturating_sub(1)];
        let b = src[(i + 1).min(n - 1)];
        let span = step * ((i + 1).min(n - 1) - i.saturating_sub(1)) as f32;
        if (a - b) / span > STEEP {
            levels[i] = (src[i] / STEP_H).floor() * STEP_H;
        }
    }
    monotone(levels);
}

/// Unit direction of the line at point `i`.
pub fn tangent(line: &[(f32, f32)], i: usize) -> (f32, f32) {
    let a = line[i.saturating_sub(1)];
    let b = line[(i + 1).min(line.len() - 1)];
    let (dx, dz) = (b.0 - a.0, b.1 - a.1);
    let l = (dx * dx + dz * dz).sqrt().max(1e-6);
    (dx / l, dz / l)
}

/// Catmull-Rom curve through the points, at most `seg` m between samples.
fn smooth(p: &[(f32, f32)], seg: f32) -> Vec<(f32, f32)> {
    let n = p.len();
    let mut out = vec![p[0]];
    for i in 0..n - 1 {
        let p0 = p[i.saturating_sub(1)];
        let (p1, p2) = (p[i], p[i + 1]);
        let p3 = p[(i + 2).min(n - 1)];
        let len = ((p2.0 - p1.0).powi(2) + (p2.1 - p1.1).powi(2)).sqrt();
        let k = ((len / seg.max(0.5)).ceil() as usize).max(1);
        for j in 1..=k {
            let t = j as f32 / k as f32;
            out.push((cr(p0.0, p1.0, p2.0, p3.0, t), cr(p0.1, p1.1, p2.1, p3.1, t)));
        }
    }
    out
}

fn cr(a: f32, b: f32, c: f32, d: f32, t: f32) -> f32 {
    let t2 = t * t;
    0.5 * (2.0 * b
        + (c - a) * t
        + (2.0 * a - 5.0 * b + 4.0 * c - d) * t2
        + (3.0 * b - a - 3.0 * c + d) * t2 * t)
}

/// Points every `step` m along the polyline (the end point is kept).
fn resample(p: &[(f32, f32)], step: f32) -> Vec<(f32, f32)> {
    let mut out = vec![p[0]];
    let mut need = step;
    for w in p.windows(2) {
        let (a, b) = (w[0], w[1]);
        let len = ((b.0 - a.0).powi(2) + (b.1 - a.1).powi(2)).sqrt();
        let mut at = 0.0;
        while len - at >= need {
            at += need;
            let t = at / len;
            out.push((lerp(a.0, b.0, t), lerp(a.1, b.1, t)));
            need = step;
        }
        need -= len - at;
    }
    let last = p[p.len() - 1];
    let tail = out[out.len() - 1];
    if (last.0 - tail.0).abs() + (last.1 - tail.1).abs() > step * 0.25 {
        out.push(last);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::water::grid::slope_grid;

    #[test]
    fn level_falls_and_flows_downhill() {
        // Hill: 60 m in the east, falling 0.1 m per m to the west.
        let h = slope_grid(64, 16, |x, _| (x * 0.1 - 10.0).max(0.0));
        let g = Grid {
            heights: &h,
            cols: 64,
            rows: 16,
            ox: 0.0,
            oz: 0.0,
            cell: 8.0,
        };
        // Clicked from the valley up the hill: the river must still flow downhill.
        let r = build(
            &g,
            &[(40.0, 64.0), (300.0, 70.0), (480.0, 60.0)],
            12.0,
            2.0,
            6.0,
        );
        assert!(r.len() > 50);
        assert!(r[0].x > r[r.len() - 1].x, "source is the upper end");
        for w in r.windows(2) {
            assert!(w[1].level <= w[0].level, "never uphill");
        }
        assert!(r[0].level > 30.0, "source high up, not at sea level");
        assert!(r[r.len() - 1].level >= SEA);
        assert!(r[0].width < r[10].width, "narrow at the spring");
    }

    #[test]
    fn bump_is_cut_not_climbed() {
        let mut l = vec![5.0, 4.0, 6.0, 3.0, 3.5, -2.0];
        monotone(&mut l);
        assert_eq!(l, vec![5.0, 4.0, 4.0, 3.0, 3.0, SEA]);
    }

    #[test]
    fn steep_stretch_gets_steps() {
        let mut l: Vec<f32> = (0..20).map(|i| 20.0 - i as f32 * 0.7).collect();
        terrace(&mut l, 6.0);
        assert!(
            l.iter().all(|v| (v / STEP_H).fract().abs() < 1e-4),
            "pools on whole steps"
        );
        assert!(l.windows(2).all(|w| w[1] <= w[0]));
        let flat_count = l.windows(2).filter(|w| w[0] == w[1]).count();
        assert!(flat_count > 3, "pools between the falls");
    }
}
