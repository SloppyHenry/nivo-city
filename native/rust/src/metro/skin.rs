//! What a tunnel between two stations looks like and what one stands on in it: concrete or
//! brick walls, walkways, ballast, sleepers, rails, pillars and lamps, each with its own tile.
//! Picture and collision come from the same quads, so nobody can sink into what is drawn.

use super::line::Section;
use super::quads::{Bend, Skin, Tile};
use super::tube::{OPEN, Path};
use crate::alignment::fit::wrap;

/// Nominal length in m of one tunnel piece; whole pieces fill a track, stretched a little.
pub const PIECE: f64 = 8.0;
/// How many pieces fill a track of `length` m: always an even number.
pub fn pieces(length: f64) -> usize {
    (length / (2.0 * PIECE)).round().max(1.0) as usize * 2
}

/// Clear width, walkway and heights above the rail top in m; the same as in the stations.
pub const WALL: f64 = 4.5;
pub const EDGE: f64 = 3.75;
pub const WALK: f64 = 0.95;
const TOP: f64 = 4.45;
const BED: f64 = -0.25;
/// Track axis, half gauge, half width of a rail and height of the sleepers in m.
const AXIS: f64 = 2.0;
const GAUGE: f64 = 0.72;
const RAIL: f64 = 0.06;
const SLEEPER: f64 = -0.12;
/// Cables on the wall: depth and height in m.
const CABLE: f64 = 4.4;
const CABLES: [f64; 2] = [2.7, 3.1];
/// Panels of the wall and distances of sleepers, pillars, lamps and exit plates in m.
const PANEL: f64 = 4.0;
const SLEEPERS: f64 = 0.8;
const PILLARS: f64 = 4.0;
pub const LAMPS: f64 = 12.0;
pub const EXITS: f64 = 48.0;
/// Signals stand this far before a station (m).
pub const SIGNAL: f64 = 11.0;
/// So long are the parts built of brick with wooden sleepers, or of concrete (m).
const ERA: f64 = 48.0;

/// Even number from 0 on for a place; equal on every machine.
fn dice(a: u64, b: u64) -> u64 {
    let mut h = a.wrapping_mul(0x9E37_79B9_7F4A_7C15) ^ b.wrapping_mul(0xC2B2_AE3D_27D4_EB4F);
    h ^= h >> 29;
    h = h.wrapping_mul(0xBF58_476D_1CE4_E5B9);
    h ^ (h >> 32)
}

impl Bend<'_> {
    /// Strip of the cross-section from (x, y) `a` to `b` between two ways; U runs along with
    /// `len` m per tile, V from `v[0]` at `a` to `v[1]` at `b`.
    fn strip(&mut self, tile: Tile, w: [f64; 2], a: [f64; 2], b: [f64; 2], len: f64, v: [f64; 2]) {
        let n = if a[1] == b[1] {
            [0.0, if a[1] == TOP { -1.0 } else { 1.0 }, 0.0]
        } else {
            [-a[0].signum(), 0.0, 0.0]
        };
        self.quad(
            tile,
            [a[0], a[1], w[0]],
            [0.0, 0.0, w[1] - w[0]],
            [b[0] - a[0], b[1] - a[1], 0.0],
            n,
            [[w[0] / len, v[0]], [w[1] / len, v[1]]],
        );
    }

    /// Rails and sleepers of one track at `x` across between two ways.
    fn rails(&mut self, w: [f64; 2], x: f64) {
        for x in [x - GAUGE, x + GAUGE] {
            let (l, r) = (x - RAIL, x + RAIL);
            self.strip(Tile::RailHead, w, [l, 0.0], [r, 0.0], 1.0, [0.0, 1.0]);
            for (x, out) in [(l, -1.0), (r, 1.0)] {
                self.quad(
                    Tile::Rust,
                    [x, BED, w[0]],
                    [0.0, 0.0, w[1] - w[0]],
                    [0.0, -BED, 0.0],
                    [out, 0.0, 0.0],
                    [[w[0], 0.25], [w[1], 0.0]],
                );
            }
        }
    }

    fn sleeper(&mut self, tile: Tile, w: f64, x: f64) {
        let (half, l) = (0.125, 1.25);
        let u = [2.0 * l, 0.0, 0.0];
        self.quad(
            tile,
            [x - l, SLEEPER, w - half],
            u,
            [0.0, 0.0, 2.0 * half],
            [0.0, 1.0, 0.0],
            [[0.0, 0.0], [1.0, 1.0]],
        );
        for out in [-1.0, 1.0] {
            self.quad(
                tile,
                [x - l, SLEEPER, w + out * half],
                u,
                [0.0, BED - SLEEPER, 0.0],
                [0.0, 0.0, out],
                [[0.0, 0.0], [1.0, 0.5]],
            );
        }
    }

    fn pillar(&mut self, w: f64) {
        let r = 0.25;
        let uv = [[0.0, 1.0], [1.0, 0.0]];
        let v = [0.0, TOP - BED, 0.0];
        for s in [-1.0, 1.0] {
            let along = [0.0, 0.0, 2.0 * r];
            self.quad(
                Tile::Pillar,
                [s * r, BED, w - r],
                along,
                v,
                [s, 0.0, 0.0],
                uv,
            );
            let across = [2.0 * r, 0.0, 0.0];
            self.quad(
                Tile::Pillar,
                [-r, BED, w + s * r],
                across,
                v,
                [0.0, 0.0, s],
                uv,
            );
        }
    }

    /// Box on wall `side` (-1, 1), `deep` m thick, between heights `y`, `half` m to both sides.
    fn plate(&mut self, tile: Tile, w: f64, side: f64, deep: f64, y: [f64; 2], half: f64) {
        let uv = [[0.0, 1.0], [1.0, 0.0]];
        let x = side * (WALL - deep);
        let (long, high) = ([0.0, 0.0, 2.0 * half], [0.0, y[1] - y[0], 0.0]);
        let out = [side * deep, 0.0, 0.0];
        self.quad(tile, [x, y[0], w - half], long, high, [-side, 0.0, 0.0], uv);
        for (h, n) in [(y[0], -1.0), (y[1], 1.0)] {
            self.quad(tile, [x, h, w - half], long, out, [0.0, n, 0.0], uv);
        }
        for n in [-1.0, 1.0] {
            self.quad(tile, [x, y[0], w + n * half], out, high, [0.0, 0.0, n], uv);
        }
    }

    fn walls(&mut self, id: u64, w: [f64; 2]) {
        let mid = 0.5 * (w[0] + w[1]);
        let brick = is_brick(id, mid);
        for s in [-1.0, 1.0] {
            let panel = (mid / PANEL).floor() as u64 * 2 + u64::from(s > 0.0);
            let wall = match (brick, dice(id, panel + 7) % 4) {
                (true, _) => Tile::Brick,
                (_, 0) => Tile::Wet,
                _ => Tile::Concrete,
            };
            let (x, e, c) = (s * WALL, s * EDGE, s * CABLE);
            self.strip(wall, w, [x, WALK], [x, TOP], PANEL, [1.0, 0.0]);
            self.strip(Tile::Walkway, w, [e, WALK], [x, WALK], 2.0, [1.0, 0.0]);
            let low = (WALK - BED) / 1.25;
            self.strip(Tile::Side, w, [e, BED], [e, WALK], 2.0, [1.0, 1.0 - low]);
            let [y0, y1] = CABLES;
            self.strip(Tile::Cables, w, [c, y0], [c, y1], 2.0, [1.0, 0.0]);
            self.strip(Tile::Cables, w, [c, y1], [x, y1], 2.0, [0.02, 0.0]);
            self.quad(
                Tile::Cables,
                [c, y0, w[0]],
                [0.0, 0.0, w[1] - w[0]],
                [x - c, 0.0, 0.0],
                [0.0, -1.0, 0.0],
                [[w[0] / 2.0, 0.98], [w[1] / 2.0, 1.0]],
            );
        }
        let (e, x) = (EDGE, WALL);
        self.strip(Tile::Ballast, w, [-e, BED], [e, BED], 2.0, [0.0, e]);
        self.strip(Tile::Ceiling, w, [-x, TOP], [x, TOP], 4.0, [0.0, 0.5 * x]);
    }
}

/// Whether the tunnel of track `id` is an old one of brick around way `w`.
fn is_brick(id: u64, w: f64) -> bool {
    dice(id, (w / ERA).floor() as u64).is_multiple_of(3)
}

/// Places `first + i * gap` between two ways.
fn each(w: [f64; 2], first: f64, gap: f64) -> impl Iterator<Item = (usize, f64)> {
    let from = ((w[0] - first) / gap).ceil().max(0.0) as usize;
    (from..)
        .map(move |i| (i, first + i as f64 * gap))
        .take_while(move |q| q.1 < w[1])
}

/// Even places are on the right wall.
fn side(i: usize) -> f64 {
    if i.is_multiple_of(2) { 1.0 } else { -1.0 }
}

/// Pieces `range` of the track `id`. Around the points `open` (xz) there are no pillars.
pub fn tunnel(path: &Path, id: u32, range: std::ops::Range<usize>, open: &[[f64; 2]]) -> Skin {
    let long = pieces(path.length()) as f64 * PIECE;
    let spot = |w: f64| path.at(w / long * path.length());
    let w = [range.start, range.end].map(|k| k as f64 * PIECE);
    let step = if path.straight(spot(w[0]).s, spot(w[1]).s) {
        PANEL
    } else {
        0.5 * PANEL
    };
    let mut b = Bend {
        spot: &spot,
        turn: spot(w[0]).h,
        skin: Skin::default(),
    };
    let id = u64::from(id);
    for i in 0..((w[1] - w[0]) / step).round() as usize {
        let part = [w[0] + i as f64 * step, w[0] + (i + 1) as f64 * step];
        b.walls(id, part);
        b.rails(part, -AXIS);
        b.rails(part, AXIS);
    }
    for (_, at) in each(w, 0.5 * SLEEPERS, SLEEPERS) {
        for x in [-AXIS, AXIS] {
            b.sleeper(sleeper_of(id, at), at, x);
        }
    }
    for (_, at) in each(w, 0.5 * PILLARS, PILLARS) {
        let q = spot(at);
        if open.iter().all(|o| (o[0] - q.x).hypot(o[1] - q.z) >= OPEN) {
            b.pillar(at);
        }
    }
    for (i, at) in each(w, 0.5 * LAMPS, LAMPS) {
        b.plate(Tile::Lamp, at, side(i), 0.12, [3.4, 3.7], 0.3);
    }
    for (i, at) in each(w, 0.5 * EXITS, EXITS) {
        b.plate(Tile::Exit, at, side(i), 0.06, [3.35, 3.65], 0.3);
    }
    for (at, s) in [(SIGNAL, -1.0), (long - SIGNAL, 1.0)] {
        if at >= w[0] && at < w[1] {
            b.plate(Tile::Signal, at, s, 0.2, [3.3, 3.55], 0.12);
        }
    }
    b.skin
}

fn sleeper_of(id: u64, w: f64) -> Tile {
    if is_brick(id, w) {
        Tile::WoodenSleeper
    } else {
        Tile::ConcreteSleeper
    }
}

/// Rails and sleepers of a single track along `at`; `light` tells across, height, way and
/// heading in the tunnel it lies in.
pub fn track(at: &[Section], light: impl Fn([f32; 3]) -> Option<[f64; 4]>) -> Skin {
    let (Some(a), Some(z)) = (at.first(), at.last()) else {
        return Skin::default();
    };
    let spot = |w: f64| {
        let i = at.partition_point(|q| q.s <= w).clamp(1, at.len() - 1);
        super::route::blend(&at[i - 1], &at[i], w)
    };
    let mut b = Bend {
        spot: &spot,
        turn: a.h,
        skin: Skin::default(),
    };
    let n = ((z.s - a.s) / 2.0).ceil().max(1.0) as usize;
    let part = |i: usize| a.s + (z.s - a.s) * i as f64 / n as f64;
    for i in 0..n {
        b.rails([part(i), part(i + 1)], 0.0);
    }
    for (_, w) in each([a.s, z.s], a.s + 0.5 * SLEEPERS, SLEEPERS) {
        b.sleeper(Tile::ConcreteSleeper, w, 0.0);
    }
    let mut skin = b.skin;
    for v in skin.quads.iter_mut().flatten().flatten() {
        if let Some([x, y, w, h]) = light(v.p) {
            let near = f64::from(v.at[3]);
            v.at = [x, y, w, near + wrap(h - near)].map(|k| k as f32);
        }
    }
    skin
}

/// `p` kept on the walkway of a tunnel along `path`: nobody steps off its edge onto the
/// rails. None if `p` is not in this tunnel.
pub fn on_walkway(path: &Path, p: [f64; 3], room: f64) -> Option<[f64; 2]> {
    let (q, across) = path.nearest([p[0], p[2]])?;
    let inside = across.abs() < WALL + 1.0 && (p[1] - q.y - WALK).abs() < 3.0;
    if across.abs() >= EDGE + room {
        return inside.then_some([p[0], p[2]]);
    }
    let x = across.signum() * (EDGE + room);
    inside.then(|| [q.x - q.h.sin() * x, q.z + q.h.cos() * x])
}
