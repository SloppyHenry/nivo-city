//! Track bed of a station with the tiles and distances of the tunnels, so nothing changes at the
//! openings.

use super::line::Section;
use super::net::Station;
use super::quads::{Bend, Skin, Tile};
use super::skin::{AXIS, BED, PIECE, PILLARS, SLEEPERS, each};

/// Half width of the ballast, which ends inside the platforms, and height of the ceiling (m).
const HALF: f64 = 3.9;
const TOP: f64 = 4.7;
/// Head of a pillar: half width and lower edge (m). The ceiling of the station is open above it.
const HEAD: f64 = 0.42;
const HEAD_LOW: f64 = 4.45;

impl Bend<'_> {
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
    b.skin
}
