//! Textured quads bent along a track: positions, tangents for the relief and what the light in
//! the tunnel needs.

use super::line::Section;
use crate::alignment::fit::wrap;

/// The tiles in the order the game knows them.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Tile {
    Concrete,
    Wet,
    Brick,
    Cables,
    Walkway,
    Side,
    Ceiling,
    Pillar,
    Ballast,
    ConcreteSleeper,
    WoodenSleeper,
    RailHead,
    Rust,
    Lamp,
    Exit,
    Signal,
}

pub const TILES: usize = 16;

#[derive(Clone, Copy, Debug)]
pub struct Vertex {
    pub p: [f32; 3],
    pub n: [f32; 3],
    /// Direction of growing U and the side of the picture's upper edge.
    pub t: [f32; 4],
    pub uv: [f32; 2],
    /// For the light: across, above the rail top, way along the tunnel and heading there.
    pub at: [f32; 4],
}

#[derive(Default)]
pub struct Skin {
    /// Four corners per quad and tile.
    pub quads: [Vec<[Vertex; 4]>; TILES],
}

/// A point of the cross-section `way` m along: across (right of the heading) and up.
pub type Local = [f64; 3];

/// Lays quads given in tunnel coordinates along a track.
pub struct Bend<'a> {
    pub spot: &'a dyn Fn(f64) -> Section,
    /// Heading at the begin; all others continue from it without a jump.
    pub turn: f64,
    pub skin: Skin,
}

impl Bend<'_> {
    fn corner(&self, [x, y, w]: Local, n: Local, t: Local, up: Local, uv: [f64; 2]) -> Vertex {
        let s = (self.spot)(w);
        let h = self.turn + wrap(s.h - self.turn);
        let (c, i) = (h.cos(), h.sin());
        let turned = |v: Local| {
            [
                (c * v[2] - i * v[0]) as f32,
                v[1] as f32,
                (i * v[2] + c * v[0]) as f32,
            ]
        };
        // Right-handed in the world: across × up = -along.
        let cross = [
            -(n[1] * t[2] - n[2] * t[1]),
            -(n[2] * t[0] - n[0] * t[2]),
            -(n[0] * t[1] - n[1] * t[0]),
        ];
        let side = cross[0] * up[0] + cross[1] * up[1] + cross[2] * up[2];
        let [tx, ty, tz] = turned(t);
        Vertex {
            p: [(s.x - i * x) as f32, (s.y + y) as f32, (s.z + c * x) as f32],
            n: turned(n),
            t: [tx, ty, tz, if side < 0.0 { -1.0 } else { 1.0 }],
            uv: uv.map(|v| v as f32),
            at: [x as f32, y as f32, w as f32, h as f32],
        }
    }

    /// Quad from `a` (picture's `uv[0]`) along `u` and `v` (to `uv[1]`), seen from side `n`.
    pub fn quad(&mut self, tile: Tile, a: Local, u: Local, v: Local, n: Local, uv: [[f64; 2]; 2]) {
        let unit = |d: Local, sign: f64| {
            let l = (d[0] * d[0] + d[1] * d[1] + d[2] * d[2]).sqrt().max(1e-9);
            d.map(|k| k / l * sign)
        };
        let [[u0, v0], [u1, v1]] = uv;
        let t = unit(u, if u1 < u0 { -1.0 } else { 1.0 });
        let up = unit(v, if v1 < v0 { 1.0 } else { -1.0 });
        let at = |i: f64, j: f64| {
            let p = std::array::from_fn(|k| a[k] + u[k] * i + v[k] * j);
            let uv = [u0 + (u1 - u0) * i, v0 + (v1 - v0) * j];
            self.corner(p, n, t, up, uv)
        };
        let mut q = [at(0.0, 0.0), at(1.0, 0.0), at(1.0, 1.0), at(0.0, 1.0)];
        // The engine sees triangles from the side on which they run clockwise.
        let d = |i: usize, k: usize| q[i].p[k] - q[0].p[k];
        let c = [
            d(1, 1) * d(2, 2) - d(1, 2) * d(2, 1),
            d(1, 2) * d(2, 0) - d(1, 0) * d(2, 2),
            d(1, 0) * d(2, 1) - d(1, 1) * d(2, 0),
        ];
        let m = q[0].n;
        if c[0] * m[0] + c[1] * m[1] + c[2] * m[2] > 0.0 {
            q.swap(1, 3);
        }
        self.skin.quads[tile as usize].push(q);
    }
}

impl Skin {
    /// Triangles one can stand on or run into: everything but the small plates on the walls.
    pub fn solid(&self) -> Vec<[f32; 3]> {
        let plates = [Tile::Cables, Tile::Lamp, Tile::Exit, Tile::Signal].map(|t| t as usize);
        let kept = self.quads.iter().enumerate();
        let kept = kept.filter(|(i, _)| !plates.contains(i));
        kept.flat_map(|(_, q)| q)
            .flat_map(|q| [0, 1, 2, 0, 2, 3].map(|k| q[k].p))
            .collect()
    }
}
