//! Track bed of a station with the tiles and distances of the tunnels, so nothing changes at the
//! openings.

use super::line::Section;
use super::net::Station;
use super::quads::{Bend, Skin, Tile};
use super::skin::{AXIS, BED, EDGE, PIECE, PILLARS, SLEEPERS, WALK, WALL, each};

/// Half width of the ballast, which ends inside the platforms, and height of the ceiling (m).
const HALF: f64 = 3.9;
const TOP: f64 = 4.7;
/// Head of a pillar: half width and lower edge (m). The ceiling of the station is open above it.
const HEAD: f64 = 0.42;
const HEAD_LOW: f64 = 4.45;

/// Frame of an opening to a tunnel: inner and outer edge of its posts, lower and upper edge of
/// its beam, and how far it stands in the station and in the tunnel (m).
const POST: [f64; 2] = [4.235, 4.65];
const BEAM: [f64; 2] = [4.16, 4.74];
const FRAME: [f64; 2] = [0.56, 0.12];
/// Edge of the platform and start of the curb stone that leads from it to the walkway, on both
/// sides of the opening, and how far it lies above the floor (m).
const PLATFORM_EDGE: f64 = 3.45;
const CURB: [f64; 2] = [0.51, 1.2];
const CURB_LIFT: f64 = 0.004;

impl Bend<'_> {
    /// Clean end of the station at way `end`; the tunnel lies in direction `out` (-1, 1).
    fn portal(&mut self, end: f64, out: f64) {
        let (a, b) = (end - out * FRAME[0], end + out * FRAME[1]);
        let long = b - a;
        let (n, deep) = (long.abs() / 4.0, [0.0, 0.0, long]);
        let ([x0, x1], [y0, y1]) = (POST, BEAM);
        for s in [-1.0, 1.0] {
            let up = [0.0, y1 - WALK, 0.0];
            let v = (y1 - WALK) / 4.0;
            let inner = [s * x0, WALK, a];
            let uv = [[0.0, v], [n, 0.0]];
            self.quad(Tile::Concrete, inner, deep, up, [-s, 0.0, 0.0], uv);
            for (w, face) in [(a, -out), (b, out)] {
                let wide = [s * (x1 - x0), 0.0, 0.0];
                let uv = [[0.0, v], [(x1 - x0) / 4.0, 0.0]];
                let front = [0.0, 0.0, face];
                self.quad(Tile::Concrete, [s * x0, WALK, w], wide, up, front, uv);
            }
            self.curb(end, out, s);
        }
        let wide = [2.0 * x0, 0.0, 0.0];
        let uv = [[0.0, 0.0], [2.0 * x0 / 4.0, n]];
        let below = [0.0, -1.0, 0.0];
        self.quad(Tile::Concrete, [-x0, y0, a], wide, deep, below, uv);
        for (w, face) in [(a, -out), (b, out)] {
            let uv = [[0.0, (y1 - y0) / 4.0], [2.0 * x0 / 4.0, 0.0]];
            let high = [0.0, y1 - y0, 0.0];
            self.quad(
                Tile::Concrete,
                [-x0, y0, w],
                wide,
                high,
                [0.0, 0.0, face],
                uv,
            );
        }
    }

    /// The platform on side `s` stands further out than the walkway: its edge runs over slowly.
    fn curb(&mut self, end: f64, out: f64, s: f64) {
        let (a, b) = (end - out * CURB[0], end + out * CURB[1]);
        let run = [s * (EDGE - PLATFORM_EDGE), 0.0, b - a];
        let (n, top) = ((b - a).abs() / 2.0, WALK + CURB_LIFT);
        let from = s * PLATFORM_EDGE;
        let wide = [s * (WALL - EDGE), 0.0, 0.0];
        let uv = [[0.0, 1.0], [n, 0.0]];
        self.quad(
            Tile::Walkway,
            [from, top, a],
            run,
            wide,
            [0.0, 1.0, 0.0],
            uv,
        );
        let high = [0.0, top - BED, 0.0];
        let v = 1.0 - (top - BED) / 1.25;
        let foot = [from, BED, a];
        self.quad(
            Tile::Side,
            foot,
            run,
            high,
            [-s, 0.0, 0.0],
            [[0.0, 1.0], [n, v]],
        );
        // Closes the hollow below the edge of the platform.
        let uv = [[0.0, 1.0], [0.3, v]];
        let back = [s * 0.6, 0.0, 0.0];
        self.quad(Tile::Side, foot, back, high, [0.0, 0.0, -out], uv);
    }

    /// Pillar between the tracks, from the bed up to height `top`.
    pub fn pillar(&mut self, w: f64, top: f64) {
        let r = 0.25;
        let uv = [[0.0, 1.0], [1.0, 0.0]];
        let v = [0.0, top - BED, 0.0];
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

    /// Head of the pillar `w` along, up to the ceiling of the station.
    fn head(&mut self, w: f64) {
        let (r, high) = (HEAD, [0.0, TOP - HEAD_LOW, 0.0]);
        let (long, wide) = ([0.0, 0.0, 2.0 * r], [2.0 * r, 0.0, 0.0]);
        let uv = [[0.0, 0.1], [1.0, 0.0]];
        for s in [-1.0, 1.0] {
            let side = [s * r, HEAD_LOW, w - r];
            self.quad(Tile::Pillar, side, long, high, [s, 0.0, 0.0], uv);
            let front = [-r, HEAD_LOW, w + s * r];
            self.quad(Tile::Pillar, front, wide, high, [0.0, 0.0, s], uv);
        }
        let below = [-r, HEAD_LOW, w - r];
        let uv = [[0.0, 0.0], [1.0, 0.18]];
        self.quad(Tile::Pillar, below, wide, long, [0.0, -1.0, 0.0], uv);
    }
}

/// Ballast, both tracks and the pillars between them.
pub fn bed(hall: &Station) -> Skin {
    let (c, i) = (hall.h.cos(), hall.h.sin());
    let spot = |w: f64| {
        let s = w - 0.5 * hall.len;
        Section {
            x: hall.x + c * s,
            z: hall.z + i * s,
            h: hall.h,
            y: hall.y,
            s: w,
        }
    };
    let mut b = Bend {
        spot: &spot,
        turn: hall.h,
        skin: Skin::default(),
    };
    let all = [0.0, hall.len];
    for (_, at) in each(all, 0.0, PIECE) {
        let part = [at, (at + PIECE).min(hall.len)];
        let x = HALF;
        b.strip(Tile::Ballast, part, [-x, BED], [x, BED], 2.0, [0.0, x]);
        b.rails(part, -AXIS);
        b.rails(part, AXIS);
    }
    for (_, at) in each(all, 0.5 * SLEEPERS, SLEEPERS) {
        for x in [-AXIS, AXIS] {
            b.sleeper(Tile::ConcreteSleeper, at, x);
        }
    }
    for (_, at) in each(all, 0.5 * PILLARS, PILLARS) {
        b.pillar(at, TOP);
        b.head(at);
    }
    b.portal(0.0, -1.0);
    b.portal(hall.len, 1.0);
    b.skin
}
