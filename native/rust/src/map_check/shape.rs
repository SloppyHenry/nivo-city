//! Street shape: grade over the class limit and curves under the minimum radius.

use super::input::{Input, Kind, Out, PROFILE, RAIL};

/// Grades are measured over at least this run in m (no noise from tight points).
const GRADE_RUN: f32 = 4.0;
/// Tolerance over the limit (rounding of stored heights).
const GRADE_TOL: f32 = 0.002;
/// Points closer than this are merged before the curve radius is measured.
const CURVE_STEP: f32 = 2.0;
/// A curve counts as too tight below this share of the minimum radius.
const CURVE_TOL: f32 = 0.9;

fn dist(a: [f32; 3], b: [f32; 3]) -> f32 {
    (b[0] - a[0]).hypot(b[1] - a[1])
}

/// Steepest place of every street (not rails): one finding per segment over its limit;
/// a = grade, b = limit. On terrain a street without a stored profile gets its heights from
/// the game, which keeps the limit between its ends: there only the ends count.
pub fn grades(inp: &Input, out: &mut Out) {
    let hilly = inp.water.heights.iter().any(|h| h.abs() > 0.01);
    for s in inp.segs.iter().filter(|s| !s.has(RAIL)) {
        let line = inp.line(s);
        let limit = inp.grade_limit(s.cls);
        let mut worst = (0.0f32, [0.0f32; 2]);
        let follows = hilly && !s.has(PROFILE) && line.len() > 2;
        if follows {
            let run: f32 = line.windows(2).map(|w| dist(w[0], w[1])).sum();
            let mid = line[line.len() / 2];
            let rise = (line[line.len() - 1][2] - line[0][2]).abs();
            worst = (rise / run.max(0.5), [mid[0], mid[1]]);
        }
        let steps = if follows {
            0
        } else {
            line.len().saturating_sub(1)
        };
        for i in 0..steps {
            let mut run = 0.0;
            let mut j = i;
            while j + 1 < line.len() && run < GRADE_RUN {
                run += dist(line[j], line[j + 1]);
                j += 1;
            }
            if run < 0.5 {
                continue;
            }
            let g = (line[j][2] - line[i][2]).abs() / run;
            if g > worst.0 {
                let m = [
                    (line[i][0] + line[j][0]) * 0.5,
                    (line[i][1] + line[j][1]) * 0.5,
                ];
                worst = (g, m);
            }
            if j + 1 >= line.len() {
                break;
            }
        }
        if worst.0 > limit + GRADE_TOL {
            out.add(Kind::Steep, worst.1, worst.0, limit);
        }
    }
}

/// Circumradius of three points (xz); INFINITY on a straight line.
pub fn circumradius(a: [f32; 3], b: [f32; 3], c: [f32; 3]) -> f32 {
    let area2 = ((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])).abs();
    if area2 < 1e-6 {
        return f32::INFINITY;
    }
    dist(a, b) * dist(b, c) * dist(c, a) / (2.0 * area2)
}

/// Tightest inner curve of every street (not rails) under its class radius;
/// a = radius, b = minimum. Junction corners between segments are not curves.
pub fn curves(inp: &Input, out: &mut Out) {
    for s in inp.segs.iter().filter(|s| !s.has(RAIL)) {
        let need = inp.min_radius(s.cls);
        if need <= 0.0 {
            continue;
        }
        let line = inp.line(s);
        let mut kept: Vec<[f32; 3]> = Vec::with_capacity(line.len());
        for (i, p) in line.iter().enumerate() {
            let last = i + 1 == line.len();
            match kept.last() {
                Some(q) if dist(*q, *p) < CURVE_STEP && !last => {}
                Some(q) if dist(*q, *p) < CURVE_STEP && kept.len() > 1 => {
                    let n = kept.len();
                    kept[n - 1] = *p;
                }
                _ => kept.push(*p),
            }
        }
        let mut worst = (f32::INFINITY, [0.0f32; 2]);
        for w in kept.windows(3) {
            let r = circumradius(w[0], w[1], w[2]);
            if r < worst.0 {
                worst = (r, [w[1][0], w[1][1]]);
            }
        }
        if worst.0 < need * CURVE_TOL {
            out.add(Kind::TightCurve, worst.1, worst.0, need);
        }
    }
}
