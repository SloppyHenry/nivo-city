//! River geometry from a traced cell path: smoothed line every [`STEP`] m, width and depth
//! growing with the catchment, meanders on flat ground (never up the valley side or towards
//! a house), narrow channel through the town core, water level falling monotonically.

use super::noise::fbm;
use super::rivers::Course;
use crate::terrain_tools::grid::{Field, smoothstep};
use crate::water::river::{FREEBOARD, RiverPoint, monotone, tangent, terrace};

/// Spacing of the river points in m (same as `WaterBed.STEP`).
pub const STEP: f32 = 6.0;
/// Widest channel through the town core in m.
const CORE_WIDTH: f32 = 12.0;
const MAX_WIDTH: f32 = 60.0;

/// What the shaping needs to know about the map.
pub struct Ctx<'a> {
    pub f: &'a Field,
    pub h: &'a [f32],
    pub acc: &'a [f32],
    /// Distance of each cell to the nearest house in m.
    pub house: &'a [f32],
    /// Core weight per cell (1 in the town).
    pub core: &'a [f32],
    pub rivers: f32,
    pub seed: u32,
}

impl Ctx<'_> {
    fn cell_at(&self, x: f32, z: f32) -> usize {
        let ix = (((x - self.f.ox) / self.f.cell).floor() as i32).clamp(0, self.f.cols - 1);
        let iz = (((z - self.f.oz) / self.f.cell).floor() as i32).clamp(0, self.f.rows - 1);
        self.f.idx(ix, iz)
    }

    fn ground(&self, x: f32, z: f32) -> f32 {
        self.f.height_at(self.h, x, z)
    }

    /// Room to the nearest house for a half width at (x, z).
    fn room(&self, x: f32, z: f32) -> f32 {
        self.house[self.cell_at(x, z)] - self.f.cell * 0.8
    }
}

/// River points (source first) for `course`; `lake_level` if it flows into a lake.
pub fn shape(c: &Ctx, course: &Course, lake_level: Option<f32>) -> Vec<RiverPoint> {
    let raw: Vec<[f32; 4]> = course
        .cells
        .iter()
        .map(|&i| {
            let (x, z) = c.f.center((i as i32) % c.f.cols, (i as i32) / c.f.cols);
            let km2 = c.acc[i] * c.f.cell * c.f.cell / 1.0e6;
            let w = (3.0 + 12.0 * km2.sqrt()) * (0.6 + 0.4 * c.rivers);
            [x, z, w.min(MAX_WIDTH), (0.8 + 1.1 * km2.sqrt()).min(6.0)]
        })
        .collect();
    let mut line = resample(&average(&average(&raw)), STEP);
    meander(c, &mut line);
    let line = resample(&average(&line), STEP);
    let xz: Vec<(f32, f32)> = line.iter().map(|p| (p[0], p[1])).collect();
    let n = line.len();
    let mut out: Vec<RiverPoint> = Vec::with_capacity(n);
    for (i, p) in line.iter().enumerate() {
        let core = c.core[c.cell_at(p[0], p[1])];
        let mut w = p[2].min(2.0 * c.room(p[0], p[1])).max(2.0);
        if core > 0.3 {
            w = w.min(CORE_WIDTH);
        }
        let k = ((i as f32 + 1.0) / 4.0).min(1.0);
        out.push(RiverPoint {
            x: p[0],
            z: p[1],
            width: w * (0.5 + 0.5 * k),
            depth: p[3],
            level: 0.0,
        });
    }
    let mut levels: Vec<f32> = (0..n)
        .map(|i| {
            let (tx, tz) = tangent(&xz, i);
            let half = out[i].width * 0.5;
            let (nx, nz) = (-tz * half, tx * half);
            let (x, z) = xz[i];
            c.ground(x, z)
                .min(c.ground(x + nx, z + nz))
                .min(c.ground(x - nx, z - nz))
                - FREEBOARD
        })
        .collect();
    monotone(&mut levels);
    terrace(&mut levels, STEP);
    if let Some(lv) = lake_level {
        levels.iter_mut().for_each(|l| *l = l.max(lv));
        monotone(&mut levels);
    }
    for (p, l) in out.iter_mut().zip(levels) {
        p.level = l;
    }
    out
}

/// Moving average over five points; the ends stay.
fn average(p: &[[f32; 4]]) -> Vec<[f32; 4]> {
    let n = p.len();
    (0..n)
        .map(|i| {
            if i == 0 || i + 1 == n {
                return p[i];
            }
            let (a, b) = (i.saturating_sub(2), (i + 2).min(n - 1));
            let mut s = [0.0f32; 4];
            for q in &p[a..=b] {
                for k in 0..4 {
                    s[k] += q[k];
                }
            }
            s.map(|v| v / (b - a + 1) as f32)
        })
        .collect()
}

/// Points every `step` m along the line, values interpolated; the end point is kept.
fn resample(p: &[[f32; 4]], step: f32) -> Vec<[f32; 4]> {
    let mut out = vec![p[0]];
    let mut need = step;
    for w in p.windows(2) {
        let (a, b) = (w[0], w[1]);
        let len = ((b[0] - a[0]).powi(2) + (b[1] - a[1]).powi(2)).sqrt();
        let mut at = 0.0;
        while len - at >= need {
            at += need;
            let t = at / len;
            out.push(std::array::from_fn(|k| a[k] + (b[k] - a[k]) * t));
            need = step;
        }
        need -= len - at;
    }
    let last = p[p.len() - 1];
    if need < step * 0.75 {
        out.push(last);
    }
    out
}

/// Sideways swing on flat stretches outside the town; damped where it would climb the
/// valley side or come near a house.
fn meander(c: &Ctx, line: &mut [[f32; 4]]) {
    let n = line.len();
    if n < 12 {
        return;
    }
    let xz: Vec<(f32, f32)> = line.iter().map(|p| (p[0], p[1])).collect();
    for i in 0..n {
        let (a, b) = (i.saturating_sub(6), (i + 6).min(n - 1));
        let run = STEP * (b - a) as f32;
        let slope = (c.ground(xz[a].0, xz[a].1) - c.ground(xz[b].0, xz[b].1)).abs() / run;
        let flat = 1.0 - smoothstep(0.003, 0.015, slope);
        let ends = smoothstep(0.0, 10.0, i.min(n - 1 - i) as f32);
        let free = 1.0 - c.core[c.cell_at(xz[i].0, xz[i].1)].min(1.0);
        let w = line[i][2];
        let (amp, wave) = (0.9 * w + 8.0, 10.0 * w + 90.0);
        let s = i as f32 * STEP;
        let phase = 3.0 * fbm(s, 0.0, c.seed, wave * 3.0, 2);
        let mut off = amp * flat * ends * free * (s / wave * std::f32::consts::TAU + phase).sin();
        let (tx, tz) = tangent(&xz, i);
        let (x0, z0) = xz[i];
        let g0 = c.ground(x0, z0);
        for _ in 0..4 {
            let (x, z) = (x0 - tz * off, z0 + tx * off);
            if c.ground(x, z) <= g0 + 1.0 && c.room(x, z) >= w * 0.5 {
                break;
            }
            off *= 0.5;
        }
        line[i][0] = x0 - tz * off;
        line[i][1] = z0 + tx * off;
    }
}
