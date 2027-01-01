//! Where grass grows: tufts on a fixed world grid (they never slide when the view moves), only
//! on lawns, meadows and green strips, never on streets, paths, paving or in houses.

use std::collections::HashMap;

use super::plan::{LAWN, Ring, WILD};
use crate::plan_geo::{P, closest, dist, inside};

/// Grid of the tufts (m); each is a patch that reaches its neighbours.
pub const STEP: f32 = 0.75;
/// Cell of the index (m).
const CELL: f32 = 16.0;
/// Half a patch: room between its middle and a wall, kerb or paving (m).
const MARGIN: f32 = 0.6;
/// A patch too close to an edge moves this far (m), in the first of these directions.
const NUDGE: f32 = 0.4;
const NUDGES: [P; 8] = [
    [1.0, 0.0],
    [-1.0, 0.0],
    [0.0, 1.0],
    [0.0, -1.0],
    [0.7, 0.7],
    [-0.7, 0.7],
    [0.7, -0.7],
    [-0.7, -0.7],
];
/// Bare ends of a green strip (m).
const STRIP_END: f32 = 0.4;

/// Mown grass in the city and tall grass in the country.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Grass {
    Lawn,
    Meadow,
}

/// One tuft: place, turn (radians), width, height, height above the ground.
#[derive(Clone, Copy, Debug)]
pub struct Tuft {
    pub at: P,
    pub yaw: f32,
    pub wide: f32,
    pub tall: f32,
    pub lift: f32,
}

enum Bar {
    Line(P, P, f32),
    Poly(Vec<P>),
}

/// Green strip in the middle of a street: a-b, half width, height above the ground.
type Strip = (P, P, f32, f32);

#[derive(Default)]
pub struct Field {
    rings: Vec<(Ring, u8)>,
    /// Outlines of the whole street network; what no block covers inside them is mown.
    city: Vec<Ring>,
    /// Areas drawn by hand: true = green, false = bare. The last one wins.
    drawn: Vec<(Ring, bool)>,
    /// Obstacles with their bounds, `MARGIN` included.
    bars: Vec<(P, P, Bar)>,
    strips: Vec<Strip>,
    bar_cells: HashMap<(i32, i32), Vec<u32>>,
    strip_cells: HashMap<(i32, i32), Vec<u32>>,
}

fn cells(lo: P, hi: P) -> impl Iterator<Item = (i32, i32)> {
    let c = |v: f32| (v / CELL).floor() as i32;
    let (x0, x1, z0, z1) = (c(lo[0]), c(hi[0]), c(lo[1]), c(hi[1]));
    (x0..=x1).flat_map(move |x| (z0..=z1).map(move |z| (x, z)))
}

fn cell(p: P) -> (i32, i32) {
    ((p[0] / CELL).floor() as i32, (p[1] / CELL).floor() as i32)
}

fn bounds(a: P, b: P, r: f32) -> (P, P) {
    (
        [a[0].min(b[0]) - r, a[1].min(b[1]) - r],
        [a[0].max(b[0]) + r, a[1].max(b[1]) + r],
    )
}

impl Field {
    pub fn add_block(&mut self, poly: Vec<P>, ground: u8) {
        self.rings.push((Ring::new(poly), ground));
    }

    pub fn add_city(&mut self, poly: Vec<P>) {
        self.city.push(Ring::new(poly));
    }

    pub fn add_drawn(&mut self, poly: Vec<P>, green: bool) {
        self.drawn.push((Ring::new(poly), green));
    }

    /// Street or path: no grass within `half` m of a-b.
    pub fn add_line(&mut self, a: P, b: P, half: f32) {
        let (lo, hi) = bounds(a, b, half + MARGIN);
        self.add_bar(Bar::Line(a, b, half), lo, hi);
    }

    /// House or paving: no grass in `poly`.
    pub fn add_poly(&mut self, poly: Vec<P>) {
        let r = Ring::new(poly);
        if r.poly.len() < 3 {
            return;
        }
        let (lo, hi) = bounds(r.lo, r.hi, MARGIN);
        self.add_bar(Bar::Poly(r.poly), lo, hi);
    }

    fn add_bar(&mut self, bar: Bar, lo: P, hi: P) {
        let id = self.bars.len() as u32;
        self.bars.push((lo, hi, bar));
        for c in cells(lo, hi) {
            self.bar_cells.entry(c).or_default().push(id);
        }
    }

    pub fn add_strip(&mut self, a: P, b: P, half: f32, lift: f32) {
        let id = self.strips.len() as u32;
        self.strips.push((a, b, half, lift));
        let (lo, hi) = bounds(a, b, half);
        for c in cells(lo, hi) {
            self.strip_cells.entry(c).or_default().push(id);
        }
    }

    /// Is an obstacle less than `room` m (at most `MARGIN`) from `p`?
    fn barred(&self, p: P, room: f32) -> bool {
        let Some(ids) = self.bar_cells.get(&cell(p)) else {
            return false;
        };
        ids.iter().any(|&i| {
            let (lo, hi, bar) = &self.bars[i as usize];
            if p[0] < lo[0] || p[1] < lo[1] || p[0] > hi[0] || p[1] > hi[1] {
                return false;
            }
            match bar {
                Bar::Line(a, b, half) => dist(closest(p, *a, *b).0, p) < half + room,
                Bar::Poly(poly) => {
                    inside(poly, p)
                        || (0..poly.len()).any(|k| {
                            let q = closest(p, poly[k], poly[(k + 1) % poly.len()]).0;
                            dist(q, p) < room
                        })
                }
            }
        })
    }

    fn strip(&self, p: P) -> Option<f32> {
        let ids = self.strip_cells.get(&cell(p))?;
        ids.iter().find_map(|&i| {
            let (a, b, half, lift) = self.strips[i as usize];
            let q = closest(p, a, b).0;
            // Not past the ends: the heads of a median are square, the street begins there.
            let within = dist(q, a) > STRIP_END && dist(q, b) > STRIP_END;
            (within && dist(q, p) < (half - MARGIN).max(0.1)).then_some(lift)
        })
    }

    /// Grass at `p` with its height above the ground; None where none may grow.
    pub fn grass_at(&self, p: P) -> Option<(Grass, f32)> {
        if let Some(lift) = self.strip(p) {
            return Some((Grass::Lawn, lift));
        }
        if self.barred(p, MARGIN) {
            return None;
        }
        self.kind_at(p).map(|kind| (kind, 0.0))
    }

    /// Place for the patch meant for `p`: there, or moved a little away from an edge, so
    /// narrow lawns close as well.
    fn settle(&self, p: P) -> Option<(P, Grass, f32)> {
        if let Some((kind, lift)) = self.grass_at(p) {
            return Some((p, kind, lift));
        }
        // Too deep in an obstacle for any of the moves, or no lawn at all.
        if self.barred(p, MARGIN - NUDGE) {
            return None;
        }
        self.kind_at(p)?;
        NUDGES.iter().find_map(|d| {
            let q = [p[0] + d[0] * NUDGE, p[1] + d[1] * NUDGE];
            self.grass_at(q).map(|(kind, lift)| (q, kind, lift))
        })
    }

    fn kind_at(&self, p: P) -> Option<Grass> {
        if let Some((_, green)) = self.drawn.iter().rev().find(|(r, _)| inside(&r.poly, p)) {
            return green.then_some(Grass::Lawn);
        }
        let hit = self.block_at(p);
        match hit {
            Some(LAWN) => Some(Grass::Lawn),
            Some(WILD) => Some(Grass::Meadow),
            Some(_) => None,
            // Inside the outline, but in no block: unpaved land all the same.
            None if self.city.iter().any(|r| inside(&r.poly, p)) => Some(Grass::Lawn),
            None => Some(Grass::Meadow),
        }
    }

    fn block_at(&self, p: P) -> Option<u8> {
        let mut best: Option<&(Ring, u8)> = None;
        for r in &self.rings {
            let q = &r.0;
            let boxed = p[0] >= q.lo[0] && p[1] >= q.lo[1] && p[0] <= q.hi[0] && p[1] <= q.hi[1];
            if boxed && best.is_none_or(|b| q.area < b.0.area) && inside(&q.poly, p) {
                best = Some(r);
            }
        }
        best.map(|b| b.1)
    }

    /// All tufts within `radius` of `center`, at most `max`.
    pub fn tufts(&self, center: P, radius: f32, max: usize) -> Vec<Tuft> {
        let mut out = Vec::new();
        let n = (radius / STEP).ceil() as i32;
        let (cx, cz) = (
            (center[0] / STEP).floor() as i32,
            (center[1] / STEP).floor() as i32,
        );
        for dz in -n..=n {
            for dx in -n..=n {
                let (gx, gz) = (cx + dx, cz + dz);
                let h = hash(gx, gz);
                let jitter = |bits: u32| ((bits & 255) as f32 / 255.0 - 0.5) * STEP * 0.3;
                let at = [
                    (gx as f32 + 0.5) * STEP + jitter(h),
                    (gz as f32 + 0.5) * STEP + jitter(h >> 8),
                ];
                if dist(at, center) > radius {
                    continue;
                }
                let Some((at, kind, lift)) = self.settle(at) else {
                    continue;
                };
                if out.len() >= max {
                    return out;
                }
                let r = ((h >> 24) & 63) as f32 / 63.0;
                let q = ((h >> 18) & 31) as f32 / 31.0;
                let wide = 1.0 + r * 0.15;
                let tall = match kind {
                    Grass::Lawn => 0.12 + q * 0.07,
                    Grass::Meadow => 0.3 + q * 0.3,
                };
                out.push(Tuft {
                    at,
                    yaw: ((h >> 12) & 255) as f32 / 255.0 * std::f32::consts::TAU,
                    wide,
                    tall,
                    lift,
                });
            }
        }
        out
    }
}

/// Fixed value per grid point: the same place always grows the same tuft.
fn hash(x: i32, z: i32) -> u32 {
    let mut h = (x as u32).wrapping_mul(0x9E37_79B1) ^ (z as u32).wrapping_mul(0x85EB_CA77);
    h = (h ^ (h >> 15)).wrapping_mul(0x2C1B_3C6D);
    h = (h ^ (h >> 12)).wrapping_mul(0x297A_2D39);
    h ^ (h >> 15)
}
