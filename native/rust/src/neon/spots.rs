//! Places for neon on a building model: roof edges, wall edges, and free wall for signs and
//! billboards. Everything comes from the depth pictures, so a rebuilt house needs no new data.

use super::depth::{CELL, Glow, Picture, SIDES, Side, Tri};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Kind {
    /// Upper edge of a wall: roof or setback.
    Edge = 0,
    /// Upright wall edge below a roof edge.
    Corner = 1,
    /// Strip of wall for an upright sign that stands out from the facade.
    Blade = 2,
    /// Flat strip above the ground floor for a sign along the facade.
    Band = 3,
    /// Large blank wall for a billboard.
    Wall = 4,
    /// Room for the sign above the door of a shop.
    Door = 5,
    /// Pane of a shop, see `panes`.
    Pane = 6,
}

/// Number of floats per spot in the flat list.
pub const STRIDE: usize = 7;

/// A place on the wall of `side`: from u0 to u1 along it, y0 to y1 high, `out` m outward.
#[derive(Clone, Copy, Debug)]
pub struct Spot {
    pub kind: Kind,
    pub side: Side,
    pub u: [f32; 2],
    pub y: [f32; 2],
    pub out: f32,
}

impl Spot {
    pub fn write(&self) -> [f32; STRIDE] {
        let (k, s) = (self.kind as u8 as f32, self.side as u8 as f32);
        [k, s, self.u[0], self.u[1], self.y[0], self.y[1], self.out]
    }

    pub fn read(row: &[f32]) -> Option<Self> {
        let kind = [
            Kind::Edge,
            Kind::Corner,
            Kind::Blade,
            Kind::Band,
            Kind::Wall,
            Kind::Door,
            Kind::Pane,
        ];
        Some(Self {
            kind: *kind.get(*row.first()? as usize)?,
            side: *SIDES.get(*row.get(1)? as usize)?,
            u: [*row.get(2)?, *row.get(3)?],
            y: [*row.get(4)?, *row.get(5)?],
            out: *row.get(6)?,
        })
    }
}

/// Shortest edge and shortest upright edge (m).
const EDGE_M: f32 = 3.0;
const CORNER_M: f32 = 5.0;
/// The surface above an edge lies at least this far back (m).
const STEP_M: f32 = 1.0;
/// A wall may differ this much in depth and still count as one wall.
const WALL_M: f32 = 0.6;
const FLAT_M: f32 = 0.15;
/// Upright neon and blade signs start here (m above ground), shop signs lie in this range.
const LOW_M: f32 = 4.0;
const BAND_Y: [f32; 2] = [2.75, 5.5];
const BAND_M: [f32; 2] = [2.5, 0.75];
/// A shop sign needs no more height than this (m).
const BAND_MAX: f32 = 1.25;
/// Upright signs may stand in front of balconies: steps up to this deep (m).
const BLADE_STEP: f32 = 2.2;
/// From this width of a part (m) a front gets a third upright sign in the middle.
const BLADE_GAP: f32 = 5.0;
/// Shop signs side by side, their distance, and the distance to the model's own neon (m).
const BANDS: usize = 4;
const BAND_GAP: f32 = 1.0;
const NEON_AWAY: f32 = 1.5;
/// Share of the wall around a strip that glows when the model has letters there.
const LETTERS: f32 = 0.14;
const BLADE_M: [f32; 2] = [3.5, 14.0];
/// Billboards: lowest edge, smallest and largest size (m).
const BOARD_Y: f32 = 6.0;
const BOARD_MIN: [f32; 2] = [3.5, 2.5];
const BOARD_MAX: [f32; 2] = [12.0, 9.0];

/// All places of a model, and the area (m²) that already glows as neon on its front.
pub fn find(tris: &[Tri]) -> (Vec<Spot>, f32) {
    let mut out = Vec::new();
    let mut lit = 0.0;
    for side in SIDES {
        let Some(pic) = Picture::of(side, tris) else {
            continue;
        };
        let edges = edges(&pic);
        if side == Side::Front {
            lit = pic.neon_m2();
            out.extend(blades(&pic));
            out.extend(bands(&pic));
        }
        out.extend(corners(&pic, &edges));
        out.extend(edges);
        if side != Side::Back {
            out.extend(board(&pic));
        }
    }
    (out, lit)
}

fn cells(m: f32) -> usize {
    (m / CELL).round() as usize
}

fn is_edge(p: &Picture, i: usize, j: usize) -> bool {
    let Some(d) = p.depth(i, j) else {
        return false;
    };
    let open = |k: usize| p.depth(i, j + k).is_none_or(|a| a < d - STEP_M);
    let wall = |k: usize| {
        j.checked_sub(k)
            .and_then(|r| p.depth(i, r))
            .is_some_and(|b| (b - d).abs() < WALL_M)
    };
    open(1) && open(2) && wall(cells(1.0)) && wall(cells(2.0))
}

fn edges(p: &Picture) -> Vec<Spot> {
    let mut out = Vec::new();
    for j in p.row(LOW_M)..p.ny {
        let mut from: Option<usize> = None;
        for i in 0..=p.nu {
            let on = i < p.nu && is_edge(p, i, j);
            let same = i > 0
                && matches!((p.depth(i - 1, j), p.depth(i, j)), (Some(a), Some(b)) if (a - b).abs() < FLAT_M);
            if let Some(a) = from
                && !(on && same)
            {
                if (i - a) as f32 * CELL >= EDGE_M {
                    let deep = (a..i)
                        .filter_map(|k| p.depth(k, j))
                        .fold(f32::MIN, f32::max);
                    out.push(Spot {
                        kind: Kind::Edge,
                        side: p.side,
                        u: [p.u(a) - CELL * 0.5, p.u(i - 1) + CELL * 0.5],
                        y: [p.y(j) + CELL * 0.5; 2],
                        out: deep,
                    });
                }
                from = None;
            }
            if on && from.is_none() {
                from = Some(i);
            }
        }
    }
    out
}

/// Below both ends of every roof edge as far as the wall runs down straight.
fn corners(p: &Picture, edges: &[Spot]) -> Vec<Spot> {
    let mut out = Vec::new();
    for e in edges {
        let top = p.row(e.y[0] - CELL * 0.5);
        for i in [p.column(e.u[0] + CELL * 0.5), p.column(e.u[1] - CELL * 0.5)] {
            let mut deep = e.out;
            let mut low = top;
            while low > p.row(LOW_M) {
                match p.depth(i, low - 1) {
                    Some(d) if (d - e.out).abs() < WALL_M && p.glow(i, low - 1) != Glow::Neon => {
                        deep = deep.max(d);
                        low -= 1;
                    }
                    _ => break,
                }
            }
            if (top - low) as f32 * CELL >= CORNER_M {
                out.push(Spot {
                    kind: Kind::Corner,
                    side: p.side,
                    u: [p.u(i); 2],
                    y: [p.y(low), e.y[0]],
                    out: deep,
                });
            }
        }
    }
    out
}

/// The best strip for an upright sign at both ends of the front, on wide houses also between.
fn blades(p: &Picture) -> Vec<Spot> {
    let part = p.nu * 3 / 10;
    let mut parts = vec![1..part.max(2), p.nu - part..p.nu.saturating_sub(2)];
    if part as f32 * CELL > BLADE_GAP {
        parts.push(p.nu * 4 / 10..p.nu * 6 / 10);
    }
    let mut out = Vec::new();
    for range in parts {
        let mut best: Option<(f32, Spot)> = None;
        for i in range {
            let Some((spot, windows)) = blade_at(p, i) else {
                continue;
            };
            let rim = (i.min(p.nu - i)) as f32 * CELL;
            let score = (spot.y[1] - spot.y[0]) - windows * 4.0 - rim * 0.3;
            if best.is_none_or(|(s, _)| score > s) {
                best = Some((score, spot));
            }
        }
        out.extend(best.map(|b| b.1));
    }
    out
}

fn blade_at(p: &Picture, i: usize) -> Option<(Spot, f32)> {
    let (mut lo, mut hi) = (f32::MAX, f32::MIN);
    let from = p.row(LOW_M);
    let mut to = from;
    let mut windows = 0;
    'up: while to < p.ny && ((to - from) as f32) * CELL < BLADE_M[1] {
        for k in i..(i + 2).min(p.nu) {
            let Some(d) = p.depth(k, to) else {
                break 'up;
            };
            if p.glow(k, to) == Glow::Neon || d.max(hi) - d.min(lo) > BLADE_STEP {
                break 'up;
            }
            (lo, hi) = (lo.min(d), hi.max(d));
            windows += usize::from(p.glow(k, to) == Glow::Window);
        }
        to += 1;
    }
    let spot = Spot {
        kind: Kind::Blade,
        side: p.side,
        u: [p.u(i), p.u(i) + CELL],
        y: [p.y(from), p.y(from) + (to - from) as f32 * CELL],
        out: hi,
    };
    let share = windows as f32 / ((to - from).max(1) * 2) as f32;
    (spot.y[1] - spot.y[0] >= BLADE_M[0]).then_some((spot, share))
}

/// The longest flat and dark strips between ground floor and first floor, side by side.
fn bands(p: &Picture) -> Vec<Spot> {
    let high = cells(BAND_M[1]);
    let mut all: Vec<Spot> = Vec::new();
    for j in p.row(BAND_Y[0])..p.row(BAND_Y[1]).min(p.ny.saturating_sub(high)) {
        let column = |i: usize| -> Option<f32> {
            let first = p.depth(i, j)?;
            let flat = (0..high).all(|k| {
                p.glow(i, j + k) == Glow::None
                    && p.depth(i, j + k)
                        .is_some_and(|d| (d - first).abs() < FLAT_M)
            });
            flat.then_some(first)
        };
        let mut from = 0;
        let mut last: Option<f32> = None;
        for i in 0..=p.nu {
            let now = if i < p.nu { column(i) } else { None };
            if let Some(a) = last
                && now.is_none_or(|b| (a - b).abs() >= FLAT_M)
            {
                if (i - from) as f32 * CELL >= BAND_M[0] && !lettered(p, [from, i], j) {
                    all.push(Spot {
                        kind: Kind::Band,
                        side: p.side,
                        u: [p.u(from) - CELL * 0.5, p.u(i - 1) + CELL * 0.5],
                        y: [p.y(j) - CELL * 0.5, p.y(j) - CELL * 0.5 + BAND_M[1]],
                        out: a,
                    });
                }
                last = None;
            }
            if last.is_none() {
                from = i;
            }
            last = now;
        }
    }
    all.sort_by(|a, b| (b.u[1] - b.u[0]).total_cmp(&(a.u[1] - a.u[0])));
    let mut out: Vec<Spot> = Vec::new();
    for s in all {
        let free = |o: &Spot| s.u[0] > o.u[1] + BAND_GAP || s.u[1] < o.u[0] - BAND_GAP;
        if out.len() < BANDS && out.iter().all(free) {
            out.push(taller(p, s));
        }
    }
    out
}

/// Whether the model has its own letters around a strip; a thin tube does not count.
fn lettered(p: &Picture, u: [usize; 2], j: usize) -> bool {
    let away = cells(NEON_AWAY);
    let rows = j.saturating_sub(away)..(j + cells(BAND_M[1]) + away).min(p.ny);
    let all = (rows.len() * (u[1] - u[0])) as f32;
    let lit = rows
        .flat_map(|r| (u[0]..u[1]).map(move |i| (i, r)))
        .filter(|(i, r)| p.glow(*i, *r) == Glow::Neon)
        .count() as f32;
    lit > all * LETTERS
}

/// Lets a band grow upward over dark, flat wall, so a sign knows how high it may be.
fn taller(p: &Picture, mut s: Spot) -> Spot {
    let (a, b) = (p.column(s.u[0] + CELL * 0.5), p.column(s.u[1] - CELL * 0.5));
    let mut j = p.row(s.y[1] + CELL * 0.5);
    while j < p.ny
        && s.y[1] - s.y[0] < BAND_MAX
        && (a..=b).all(|i| {
            p.glow(i, j) == Glow::None && p.depth(i, j).is_some_and(|d| (d - s.out).abs() < WALL_M)
        })
    {
        s.y[1] += CELL;
        j += 1;
    }
    s
}

/// The largest blank, dark rectangle of a wall.
fn board(p: &Picture) -> Option<Spot> {
    let most = [cells(BOARD_MAX[0]), cells(BOARD_MAX[1])];
    let mut up = vec![0usize; p.nu];
    let mut best: Option<(usize, Spot)> = None;
    for j in p.row(BOARD_Y)..p.ny {
        for (i, h) in up.iter_mut().enumerate() {
            let same = match (p.depth(i, j), j.checked_sub(1).and_then(|r| p.depth(i, r))) {
                (Some(a), Some(b)) => (a - b).abs() < FLAT_M,
                _ => false,
            };
            let dark = p.depth(i, j).is_some() && p.glow(i, j) == Glow::None;
            *h = match (dark, same) {
                (false, _) => 0,
                (true, true) => (*h + 1).min(most[1]),
                (true, false) => 1,
            };
        }
        for i in 0..p.nu {
            let mut high = up[i];
            for wide in 1..=most[0].min(i + 1) {
                let k = i + 1 - wide;
                let step = wide > 1
                    && matches!((p.depth(k, j), p.depth(k + 1, j)), (Some(a), Some(b)) if (a - b).abs() >= FLAT_M);
                high = high.min(up[k]);
                if step || (high as f32) * CELL < BOARD_MIN[1] {
                    break;
                }
                if (wide as f32) * CELL >= BOARD_MIN[0] && best.is_none_or(|(a, _)| wide * high > a)
                {
                    let y1 = p.y(j) + CELL * 0.5;
                    let spot = Spot {
                        kind: Kind::Wall,
                        side: p.side,
                        u: [p.u(k) - CELL * 0.5, p.u(i) + CELL * 0.5],
                        y: [y1 - high as f32 * CELL, y1],
                        out: p.depth(i, j).unwrap_or(0.0),
                    };
                    best = Some((wide * high, spot));
                }
            }
        }
    }
    best.map(|b| b.1)
}
