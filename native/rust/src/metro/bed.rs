//! Track bed of a station with the tiles and distances of the tunnels, so nothing changes at the
//! openings.

use super::line::Section;
use super::net::Station;
use super::quads::{Bend, Skin, Tile};
use super::skin::{AXIS, BED, PIECE, PILLARS, SLEEPERS, each};

/// Half width of the ballast, which ends inside the platforms, and height of the ceiling (m).
const HALF: f64 = 3.9;
const TOP: f64 = 4.7;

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
    }
    b.skin
}
