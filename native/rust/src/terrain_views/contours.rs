//! Contour lines of the height grid (marching squares between cell centers) and the
//! places for the height numbers on the strong lines. Coordinates are in cells:
//! (0, 0) is the center of cell (0, 0), (1, 0) the center of cell (1, 0).

use super::grid::{Grid, Rect};

/// Point where the edge from `a` (height `ha`) to `b` (height `hb`) crosses `level`.
fn cross(a: (f32, f32), b: (f32, f32), ha: f32, hb: f32, level: f32) -> (f32, f32) {
    let t = ((level - ha) / (hb - ha)).clamp(0.0, 1.0);
    (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
}

/// Segments (x0, z0, x1, z1) of the line at `level` in the square with top-left cell (ix, iz).
fn square(g: &Grid, ix: i32, iz: i32, level: f32, out: &mut Vec<[f32; 4]>) {
    let p = [
        (ix as f32, iz as f32),
        (ix as f32 + 1.0, iz as f32),
        (ix as f32 + 1.0, iz as f32 + 1.0),
        (ix as f32, iz as f32 + 1.0),
    ];
    let h = [
        g.at(ix, iz),
        g.at(ix + 1, iz),
        g.at(ix + 1, iz + 1),
        g.at(ix, iz + 1),
    ];
    let mut hits: Vec<(f32, f32)> = Vec::with_capacity(4);
    for e in 0..4 {
        let (a, b) = (e, (e + 1) % 4);
        if (h[a] >= level) != (h[b] >= level) {
            hits.push(cross(p[a], p[b], h[a], h[b], level));
        }
    }
    if hits.len() == 2 {
        out.push([hits[0].0, hits[0].1, hits[1].0, hits[1].1]);
    } else if hits.len() == 4 {
        // Saddle: pair the crossings by the mean height of the square.
        let mean = h.iter().sum::<f32>() * 0.25;
        // Center on the side of the top-left corner: the line cuts off the other two corners.
        let pairs = if (mean >= level) == (h[0] >= level) {
            [(0, 1), (2, 3)]
        } else {
            [(3, 0), (1, 2)]
        };
        for (i, j) in pairs {
            out.push([hits[i].0, hits[i].1, hits[j].0, hits[j].1]);
        }
    }
}

/// All segments of the line at `level` over the whole grid.
pub fn segments(g: &Grid, level: f32) -> Vec<[f32; 4]> {
    let mut out = Vec::new();
    for iz in 0..g.rows - 1 {
        for ix in 0..g.cols - 1 {
            square(g, ix, iz, level, &mut out);
        }
    }
    out
}

/// Height numbers on the strong lines (every `major` m) inside `r`: at most one per line
/// and block of `spacing` cells. Per label: x, z (cells), level, angle of the line (rad).
pub fn labels(g: &Grid, r: Rect, major: f32, spacing: i32) -> Vec<[f32; 4]> {
    let r = g.clip(r);
    let s = spacing.max(2);
    let mut out = Vec::new();
    if major <= 0.0 {
        return out;
    }
    let mut bz = r.z0 - r.z0.rem_euclid(s);
    while bz < r.z1 {
        let mut bx = r.x0 - r.x0.rem_euclid(s);
        while bx < r.x1 {
            block(
                g,
                Rect {
                    x0: bx,
                    z0: bz,
                    x1: bx + s,
                    z1: bz + s,
                },
                major,
                &mut out,
            );
            bx += s;
        }
        bz += s;
    }
    out
}

/// Labels of one block: the crossing nearest the block center for each strong level.
fn block(g: &Grid, b: Rect, major: f32, out: &mut Vec<[f32; 4]>) {
    let b = g.clip(Rect {
        x1: b.x1.min(g.cols - 1),
        z1: b.z1.min(g.rows - 1),
        ..b
    });
    let c = ((b.x0 + b.x1) as f32 * 0.5, (b.z0 + b.z1) as f32 * 0.5);
    let mut best: Vec<(f32, [f32; 4])> = Vec::new();
    for iz in b.z0..b.z1 {
        for ix in b.x0..b.x1 {
            let (h0, h1) = (g.at(ix, iz), g.at(ix + 1, iz));
            let (lo, hi) = (h0.min(h1), h0.max(h1));
            let level = (hi / major).floor() * major;
            if level <= lo || level > hi {
                continue;
            }
            let p = cross(
                (ix as f32, iz as f32),
                (ix as f32 + 1.0, iz as f32),
                h0,
                h1,
                level,
            );
            let d = (p.0 - c.0).powi(2) + (p.1 - c.1).powi(2);
            let gx = g.at(ix + 1, iz) - g.at(ix, iz);
            let gz = (g.at(ix, iz + 1) - g.at(ix, iz - 1)) * 0.5;
            let angle = gz.atan2(gx) + std::f32::consts::FRAC_PI_2;
            let item = [p.0, p.1, level, angle];
            match best.iter_mut().find(|(_, l)| l[2] == level) {
                Some(slot) if d < slot.0 => *slot = (d, item),
                Some(_) => {}
                None => best.push((d, item)),
            }
        }
    }
    out.extend(best.into_iter().map(|(_, l)| l));
}
