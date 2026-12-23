//! Terrain brushes along a stroke, with the kernels of the editor's brush (`terrain_tools`).
//! Cells under streets stay as they are.

use crate::geo::{self, P};
use crate::map::Map;
use crate::sculpt::{for_cells, keep_mask, margin, refit_streets};
use crate::terrain::Terrain;
use crate::terrain_tools::grid::{falloff, free, smoothstep};
use crate::terrain_tools::{erosion, kernels};

/// Share of the radius `Level` sets exactly to the height (`TerrainBrush.LEVEL_CORE`).
const LEVEL_CORE: f32 = 0.7;

#[derive(Clone, Copy)]
pub enum Brush {
    Raise(f32),
    Flatten(f32),
    /// Like `Flatten`, but the inner part gets exactly the height.
    Level(f32),
    Smooth,
    Ramp {
        from: f32,
        to: f32,
    },
    /// Only lifts, up to the height.
    Plateau(f32),
    /// Natural unevenness: amplitude in m, seed.
    Noise(f32, u32),
    /// Number of passes per dab, seed.
    Erosion(u32, u32),
    /// Ground type (`HeightField.SOIL_NAMES`).
    Soil(u8),
}

/// One brush stroke along `pts` (a single point for a dab); the number of cells touched.
pub fn brush(
    map: &mut Map,
    pts: &[P],
    radius: f32,
    strength: f32,
    op: Brush,
) -> Result<usize, String> {
    map.terrain_mut(margin())?;
    let mut t = map.terrain.take().expect("terrain");
    let locked: Vec<u8> = keep_mask(map, &t).iter().map(|k| k & 1).collect();
    let touched = stroke(&mut t, &locked, pts, radius, strength, op);
    map.terrain = Some(t);
    if !matches!(op, Brush::Soil(_)) {
        refit_streets(map);
    }
    Ok(touched)
}

fn stroke(
    t: &mut Terrain,
    locked: &[u8],
    pts: &[P],
    radius: f32,
    strength: f32,
    op: Brush,
) -> usize {
    let f = t.field();
    if let Brush::Ramp { from, to } = op {
        if pts.len() > 2 {
            return ramp(t, locked, pts, radius, strength, from, to);
        }
        let (a, b) = (pts[0], *pts.last().expect("points"));
        let (a, b) = ((a[0], a[1]), (b[0], b[1]));
        kernels::slope(&mut t.heights, &f, locked, a, b, from, to, radius, strength);
        return 1;
    }
    let base = t.heights.clone();
    let frame = t.clone_frame();
    let hs = &mut t.heights;
    let mut touched = 0;
    for (n, p) in dabs(pts, (radius * 0.5).max(t.cell))
        .into_iter()
        .enumerate()
    {
        let at = (p[0], p[1]);
        match op {
            Brush::Smooth => kernels::smooth(hs, &f, locked, at, radius, strength),
            Brush::Plateau(y) => kernels::plateau(hs, &base, &f, locked, at, radius, y, strength),
            Brush::Noise(amp, seed) => {
                kernels::noise(hs, &base, &f, locked, at, radius, amp, seed, strength)
            }
            Brush::Erosion(passes, seed) => {
                for k in 0..passes {
                    let s = seed.wrapping_mul(7919).wrapping_add(n as u32 * 64 + k);
                    erosion::erode(hs, &base, &f, locked, at, radius, strength, s);
                }
            }
            _ => {
                let r = [p[0] - radius, p[1] - radius, p[0] + radius, p[1] + radius];
                let soil = &mut t.soil;
                for_cells(&frame, r, |i, c| {
                    let d = geo::dist(c, p);
                    if let Brush::Soil(kind) = op {
                        if falloff(d, radius, 0.0) > 0.1 {
                            soil[i] = kind;
                            touched += 1;
                        }
                        return;
                    }
                    let w = weight(op, d, radius) * strength.clamp(0.0, 1.0);
                    if w <= 0.0 || !free(locked, i) {
                        return;
                    }
                    hs[i] = match op {
                        Brush::Raise(d) => hs[i] + d * w,
                        Brush::Flatten(y) | Brush::Level(y) => hs[i] + (y - hs[i]) * w,
                        _ => hs[i],
                    }
                    .clamp(f.lo, f.hi);
                    touched += 1;
                });
                continue;
            }
        }
        let b = f.box_around(at, radius);
        touched += ((b.x1 - b.x0).max(0) * (b.z1 - b.z0).max(0)) as usize;
    }
    touched
}

/// Even slope along the whole line, like `kernels::slope` for more than two points. Each cell
/// follows the nearest part of the line, so the legs of a hairpin keep their own height.
fn ramp(
    t: &mut Terrain,
    locked: &[u8],
    pts: &[P],
    half: f32,
    strength: f32,
    from: f32,
    to: f32,
) -> usize {
    let f = t.field();
    let frame = t.clone_frame();
    let total = geo::length(pts).max(1e-3);
    let mut b = [f32::MAX, f32::MAX, f32::MIN, f32::MIN];
    for p in pts {
        b = [
            b[0].min(p[0] - half),
            b[1].min(p[1] - half),
            b[2].max(p[0] + half),
            b[3].max(p[1] + half),
        ];
    }
    let hs = &mut t.heights;
    let mut touched = 0;
    for_cells(&frame, b, |i, c| {
        let mut best = (f32::MAX, 0.0);
        let mut acc = 0.0;
        for w in pts.windows(2) {
            let q = geo::closest(c, w[0], w[1]).0;
            let d = geo::dist(q, c);
            if d < best.0 {
                best = (d, acc + geo::dist(w[0], q));
            }
            acc += geo::dist(w[0], w[1]);
        }
        let w = falloff(best.0, half, kernels::SLOPE_CORE) * strength.clamp(0.0, 1.0);
        if w > 0.0 && free(locked, i) {
            let goal = from + (to - from) * (best.1 / total);
            hs[i] = (hs[i] + (goal - hs[i]) * w).clamp(f.lo, f.hi);
            touched += 1;
        }
    });
    touched
}

fn weight(op: Brush, d: f32, radius: f32) -> f32 {
    match op {
        Brush::Level(_) => {
            let w = 1.0 - smoothstep(0.0, radius, d);
            (w / (1.0 - smoothstep(0.0, 1.0, LEVEL_CORE))).clamp(0.0, 1.0)
        }
        _ => falloff(d, radius, 0.5),
    }
}

fn dabs(pts: &[P], step: f32) -> Vec<P> {
    let mut out: Vec<P> = vec![pts[0]];
    for w in pts.windows(2) {
        let n = (geo::dist(w[0], w[1]) / step).ceil().max(1.0) as usize;
        out.extend((1..=n).map(|k| geo::lerp(w[0], w[1], k as f32 / n as f32)));
    }
    out
}

/// Frame-only copy of the grid (no cell data) for cell loops while heights are borrowed.
impl Terrain {
    pub fn clone_frame(&self) -> Terrain {
        Terrain {
            heights: Vec::new(),
            water: Vec::new(),
            soil: Vec::new(),
            rivers: Vec::new(),
            lakes: Vec::new(),
            rest: Default::default(),
            ..*self
        }
    }
}
