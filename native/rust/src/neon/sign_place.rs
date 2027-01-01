//! Where the two signs of a shop hang: the room above the door is measured on the depth picture
//! of the model, so that no ledge or awning stands in front of the letters.

use super::depth::{CELL, Picture, Side, Tri};
use super::plan::Frame;
use super::spots::{Kind, Spot};

/// Height of the sign above the door: share of the model's own lettering, limits (m).
const OVER: f32 = 1.25;
const HIGH: [f32; 2] = [1.0, 2.4];
/// Middle of the sign where the model has neither lettering nor a free strip (m); lower on
/// houses that end below it.
const PLAIN_Y: f32 = 3.4;
/// With this much room (m) the sign stays flat on the wall; with less it moves outward in front
/// of ledges up to `STEP` m deep.
const ROOM: f32 = 5.5;
const FLAT: f32 = 0.05;
const STEP: f32 = 0.8;
/// The far stage is coarser; the sign moves at most this far outward to stay in front of it (m).
const FAR_STEP: f32 = 1.3;
/// Sign across the wall: width, lowest edge (m); height is 4 widths.
const WIDE: [f32; 2] = [0.8, 1.5];
const LOW: f32 = 3.7;

/// A shop house on the map.
pub struct Shop<'a> {
    /// "group/model@x,z".
    pub id: &'a str,
    /// Changes of the map (JSON), "" = none.
    pub changes: &'a str,
    pub frame: Frame,
    /// Lettering of the model: from u0 to u1 along the front, y0 to y1 high, `out` m outward.
    pub lettering: Option<[f32; 5]>,
    pub spots: Vec<Spot>,
    /// Footprint: lowest and highest x and z.
    pub foot: [f32; 4],
    /// Middle of the door customers use, along the front.
    pub door: Option<f32>,
}

/// Where the sign above the door may hang: middle, height, room along the wall.
pub struct Board {
    u: f32,
    pub y: f32,
    pub out: f32,
    pub high: f32,
    pub wide: f32,
    room: [f32; 2],
}

impl Board {
    /// Middle of a sign with half width `half`, so that it stays in its room.
    pub fn mid(&self, half: f32) -> f32 {
        let (lo, hi) = (self.room[0] + half, self.room[1] - half);
        if lo > hi {
            (self.room[0] + self.room[1]) * 0.5
        } else {
            self.u.clamp(lo, hi)
        }
    }
}

pub struct Strip {
    pub u: f32,
    pub low: f32,
    pub out: f32,
    pub wide: f32,
}

/// Room for the sign above the door of a model: around its own lettering (see
/// [`Shop::lettering`]), else around the free strip nearest to the middle, else above the door.
pub fn room(tris: &[Tri], lettering: Option<[f32; 5]>, spots: &[Spot]) -> Option<Spot> {
    let pic = Picture::of(Side::Front, tris)?;
    let ends = [pic.u(0) - CELL * 0.5, pic.u(pic.nu - 1) + CELL * 0.5];
    let mid = (ends[0] + ends[1]) * 0.5;
    let near = |s: &Spot| ((s.u[0] + s.u[1]) * 0.5 - mid).abs();
    let band = (spots.iter())
        .filter(|s| s.kind == Kind::Band && s.side == Side::Front)
        .min_by(|a, b| near(a).total_cmp(&near(b)));
    let (u, y, high, out) = match (lettering, band) {
        (Some([u0, u1, y0, y1, out]), _) => ([u0, u1], (y0 + y1) * 0.5, (y1 - y0) * OVER, out),
        (None, Some(s)) => {
            let high = (s.y[1] - s.y[0]).min(OVER);
            (s.u, (s.y[0] + s.y[1]) * 0.5, high, s.out)
        }
        (None, None) => ([mid - 0.5, mid + 0.5], PLAIN_Y, HIGH[0], f32::MIN),
    };
    let half = high.clamp(HIGH[0], HIGH[1]) * 0.5;
    let top = pic.y(pic.ny - 1) + CELL * 0.5;
    let y = if lettering.is_none() && band.is_none() {
        y.min(top - half)
    } else {
        y
    };
    let y = [y - half, y + half];
    let walls: Vec<f32> = (0..pic.nu).map(|i| outermost(&pic, i, y)).collect();
    let first = pic.column(u[0]).min(pic.nu - 1);
    let last = pic.column(u[1]).clamp(first, pic.nu - 1);
    // Trees and tables further out stand free in front of the house, the sign stays behind them.
    let most = if out == f32::MIN {
        f32::MAX
    } else {
        out + STEP
    };
    let reach = |from: f32, r: [usize; 2]| {
        let near = walls[r[0]..=r[1]].iter().copied();
        near.filter(|d| *d <= most).fold(from, f32::max)
    };
    let start = reach(out, [first, last]);
    let flat = grow(&walls, [first, last], start + FLAT);
    let wide = |r: [usize; 2]| (r[1] + 1 - r[0]) as f32 * CELL;
    let cells = if wide(flat) < ROOM.min(ends[1] - ends[0] - CELL) {
        grow(&walls, [first, last], start + STEP)
    } else {
        flat
    };
    Some(Spot {
        kind: Kind::Door,
        side: Side::Front,
        u: [pic.u(cells[0]) - CELL * 0.5, pic.u(cells[1]) + CELL * 0.5],
        y,
        out: reach(start, cells),
    })
}

/// Moves the room `door` in front of the surface of the far stage.
pub fn before_far(door: Spot, far: &[Tri]) -> Spot {
    let Some(pic) = Picture::of(Side::Front, far) else {
        return door;
    };
    let out = (0..pic.nu)
        .filter(|i| (door.u[0]..=door.u[1]).contains(&pic.u(*i)))
        .map(|i| outermost(&pic, i, door.y))
        .filter(|d| *d <= door.out + FAR_STEP)
        .fold(door.out, f32::max);
    Spot { out, ..door }
}

/// How far out column `i` reaches between two heights.
fn outermost(pic: &Picture, i: usize, y: [f32; 2]) -> f32 {
    (pic.row(y[0])..=pic.row(y[1]))
        .filter_map(|j| pic.depth(i, j))
        .fold(f32::MIN, f32::max)
}

/// Widens a run of columns while the wall reaches no further out than `most`.
fn grow(walls: &[f32], [mut a, mut b]: [usize; 2], most: f32) -> [usize; 2] {
    while a > 0 && walls[a - 1] <= most {
        a -= 1;
    }
    while b + 1 < walls.len() && walls[b + 1] <= most {
        b += 1;
    }
    [a, b]
}

impl Shop<'_> {
    pub fn board(&self) -> Board {
        let door = self.front(Kind::Door).next();
        let (y, room, out) = door.map_or_else(
            || {
                let half = HIGH[0] * 0.5;
                let y = [PLAIN_Y - half, PLAIN_Y + half];
                (y, [self.foot[0], self.foot[1]], -self.foot[2])
            },
            |s| (s.y, s.u, s.out),
        );
        let u = self.lettering.map_or(room, |l| [l[0], l[1]]);
        let mid = (u[0] + u[1]) * 0.5;
        // A board made for the shop stays where it is as long as the shop door is below it.
        let below = |d: &f32| self.lettering.is_none() || *d < u[0] || *d > u[1];
        Board {
            u: self.door.filter(below).unwrap_or(mid),
            y: (y[0] + y[1]) * 0.5,
            out,
            high: y[1] - y[0],
            wide: room[1] - room[0],
            room,
        }
    }

    /// Free strip farthest from the middle of the sign above the door, clear of it.
    pub fn strip(&self, taken: [f32; 3]) -> Strip {
        let mid = (taken[0] + taken[1]) * 0.5;
        let far = |s: &Spot| ((s.u[0] + s.u[1]) * 0.5 - mid).abs();
        let best = self
            .front(Kind::Blade)
            .max_by(|a, b| far(a).total_cmp(&far(b)));
        let (u, low, top, out) = best.map_or_else(
            || {
                let u = (self.foot[1] - 0.4).max(self.foot[0]);
                (u, LOW, LOW + 4.0 * WIDE[0], -self.foot[2])
            },
            |s| ((s.u[0] + s.u[1]) * 0.5, s.y[0], s.y[1], s.out),
        );
        let over = u > taken[0] - 0.4 && u < taken[1] + 0.4;
        let low = if over { low.max(taken[2] + 0.15) } else { low };
        Strip {
            u,
            low,
            out,
            wide: ((top - low) / 4.0).clamp(WIDE[0], WIDE[1]),
        }
    }

    fn front(&self, kind: Kind) -> impl Iterator<Item = &Spot> {
        (self.spots.iter()).filter(move |s| s.kind == kind && s.side == Side::Front)
    }
}
