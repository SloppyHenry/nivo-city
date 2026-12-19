//! Base relief before erosion: noise layers (hills, ridged mountains, valley troughs,
//! roughness) shaped by the template mask (where mountains stand, where the sea is) and a
//! gentle tilt towards the outlet so the water finds its way off the map.

use super::noise::{fbm, ridged, unit};
use super::params::{Params, Template};
use crate::terrain_tools::grid::{Field, smoothstep};

/// Mountain height at relief 1.0 in m.
const MOUNTAIN: f32 = 150.0;
const HILL: f32 = 14.0;
const VALLEY: f32 = 18.0;
/// Depth of the sea floor below the street level in m.
const SEA_FLOOR: f32 = -14.0;

/// Frame of the map in normalized coordinates: main direction of the template from the seed.
struct Frame {
    w: f32,
    h: f32,
    dir: (f32, f32),
}

impl Frame {
    fn new(f: &Field, p: &Params) -> Frame {
        Frame {
            w: f.cols as f32 * f.cell,
            h: f.rows as f32 * f.cell,
            dir: main_dir(p),
        }
    }

    /// (along, across) of world (x, z) relative to the core, in map sizes.
    fn axes(&self, p: &Params, x: f32, z: f32) -> (f32, f32) {
        let s = self.w.min(self.h).max(1.0);
        let (dx, dz) = ((x - p.center.0) / s, (z - p.center.1) / s);
        (
            dx * self.dir.0 + dz * self.dir.1,
            -dx * self.dir.1 + dz * self.dir.0,
        )
    }
}

/// Main direction of the templates (valley axis, coast normal, basin gap: downhill).
pub fn main_dir(p: &Params) -> (f32, f32) {
    let a = unit(1, p.seed) * std::f32::consts::TAU;
    (a.cos(), a.sin())
}

/// Heights of all cells (row by row), computed in bands on all cores.
pub fn relief(f: &Field, p: &Params) -> Vec<f32> {
    let frame = Frame::new(f, p);
    let mut out = vec![0.0f32; f.len()];
    let cols = f.cols.max(1) as usize;
    let threads = std::thread::available_parallelism()
        .map_or(4, |n| n.get())
        .clamp(1, 16);
    let band = f.rows.max(1) as usize / threads + 1;
    std::thread::scope(|s| {
        for (b, chunk) in out.chunks_mut(band * cols).enumerate() {
            let frame = &frame;
            s.spawn(move || {
                for (k, v) in chunk.iter_mut().enumerate() {
                    let (ix, iz) = ((k % cols) as i32, (b * band + k / cols) as i32);
                    let (x, z) = f.center(ix, iz);
                    *v = f.clamp(height(p, frame, x, z));
                }
            });
        }
    });
    out
}

fn height(p: &Params, fr: &Frame, x: f32, z: f32) -> f32 {
    let s = p.seed.wrapping_mul(31);
    let (along, across) = fr.axes(p, x, z);
    let (mask, base) = shape(p, along, across);
    let hill_k = if p.template == Template::HillTown {
        1.8
    } else {
        1.0
    };
    let mut y = base + fbm(x, z, s + 1, 420.0, 4) * HILL * p.hills * hill_k;
    let crest = ridged(x, z, s + 2, 900.0, 6);
    y += crest.powf(1.6) * mask * MOUNTAIN * p.relief;
    let rough = 1.0 + 5.0 * p.roughness;
    y += fbm(x, z, s + 4, 70.0, 3) * rough * (0.3 + mask);
    let trough = 1.0 - fbm(x, z, s + 3, 1300.0, 3).abs() * 2.5;
    y - trough.max(0.0).powi(3) * VALLEY * p.valleys * (0.4 + mask)
}

/// Mountain mask 0..1 and base height (m) of the template at the given axes.
fn shape(p: &Params, along: f32, across: f32) -> (f32, f32) {
    // A slight tilt along the main direction drains every template off the map.
    let tilt = -along * 24.0;
    let r = (along * along + across * across).sqrt();
    let (mask, base) = match p.template {
        Template::Canal => (0.12 + 0.25 * smoothstep(0.35, 0.6, r), 2.0 + tilt * 0.4),
        Template::RiverValley => {
            let d = across.abs();
            let flank = smoothstep(0.06, 0.4, d);
            (0.1 + 0.9 * flank, 2.0 + 40.0 * p.relief * flank + tilt)
        }
        Template::Coast => {
            let shore = -0.55 + 0.45 * p.sea.max(0.25);
            let land = smoothstep(shore - 0.12, shore + 0.06, across);
            let inland = smoothstep(shore + 0.1, shore + 0.6, across);
            let base = SEA_FLOOR + (3.0 - SEA_FLOOR) * land + 30.0 * inland * p.relief;
            (0.05 + 0.95 * inland, base)
        }
        Template::HillTown => (0.25 + 0.45 * smoothstep(0.25, 0.65, r), 4.0 + tilt * 0.6),
        Template::Basin => {
            let ring = smoothstep(0.14, 0.34, r) * (1.0 - 0.4 * smoothstep(0.6, 0.9, r));
            // The gap of the ring points along the main direction (down the tilt).
            let gap =
                (1.0 - smoothstep(-0.5, -0.2, along / r.max(1e-3))) * smoothstep(0.1, 0.25, r);
            let wall = ring * (1.0 - 0.9 * gap);
            (wall, 4.0 + 70.0 * p.relief * wall + tilt * gap)
        }
    };
    (mask, base - sea_edge(p, along))
}

/// Sea at the low end of the map for every template but the coast (which has its own).
fn sea_edge(p: &Params, along: f32) -> f32 {
    if p.template == Template::Coast || p.sea <= 0.0 {
        return 0.0;
    }
    let reach = 0.5 - 0.35 * p.sea;
    (1.0 - smoothstep(-reach - 0.08, -reach + 0.08, along)) * (20.0 + 30.0 * p.sea)
}
