//! What stops a boat: shores and shallows, quay walls, the edge of a waterfall, buildings,
//! piers and railings, bridges that are too low, and other boats. A hull that lies free never
//! ends up anywhere it does not fit.

use super::dynamics::Boat;
use super::{AIR, DEPTH, DRAUGHT, HALF, V2, world};
use crate::sim::traffic_wreck::overlap_sized;
use crate::solid::grid::Solids;
use crate::water::query::Scene;

/// Difference of the water level (m) under one hull that means a waterfall or a lock.
pub const LEVEL_STEP: f32 = 0.5;
/// Thickness (m) of a bridge deck below its road surface.
const DECK: f32 = 1.2;
/// Longest single step (m).
const STEP: f32 = 0.25;
/// Share of the speed into an obstacle that comes back, and of the speed along it that stays.
const BOUNCE: f32 = 0.15;
const SCRAPE: f32 = 0.985;

/// Road surfaces near the boat as triangles, to find bridges above the water.
#[derive(Default)]
pub struct Decks {
    pub tris: Vec<[[f32; 3]; 3]>,
}

impl Decks {
    /// Lowest road surface at `p` that is not below `level`; infinite without one.
    pub fn above(&self, p: V2, level: f32) -> f32 {
        self.tris
            .iter()
            .filter_map(|t| on_triangle(t, p))
            .filter(|y| *y > level - 0.3)
            .fold(f32::INFINITY, f32::min)
    }

    pub fn too_low(&self, p: V2, level: f32) -> bool {
        self.above(p, level) - DECK < level + AIR
    }
}

fn on_triangle([a, b, c]: &[[f32; 3]; 3], p: V2) -> Option<f32> {
    let det = (b[2] - c[2]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[2] - c[2]);
    if det.abs() < 1e-9 {
        return None;
    }
    let u = ((b[2] - c[2]) * (p[0] - c[0]) + (c[0] - b[0]) * (p[1] - c[2])) / det;
    let v = ((c[2] - a[2]) * (p[0] - c[0]) + (a[0] - c[0]) * (p[1] - c[2])) / det;
    let w = 1.0 - u - v;
    (u >= -1e-3 && v >= -1e-3 && w >= -1e-3).then_some(u * a[1] + v * b[1] + w * c[1])
}

/// Everything around the boat.
pub struct Around<'a> {
    pub water: &'a Scene,
    pub solids: Option<&'a Solids>,
    pub decks: &'a Decks,
    /// Other boats (x, z, yaw).
    pub boats: &'a [[f32; 3]],
}

/// Points of the hull's outline and keel (sideways, ahead), no gap wider than a metre.
pub fn probes() -> impl Iterator<Item = V2> {
    (0..=8).flat_map(|i| {
        let z = -HALF[1] + HALF[1] * 0.25 * i as f32;
        // The bow runs to a point.
        let narrow = ((z - 1.5) / (HALF[1] - 1.5)).clamp(0.0, 1.0);
        let x = HALF[0] * (1.0 - 0.75 * narrow * narrow);
        [[-x, z], [0.0, z], [x, z]]
    })
}

impl Around<'_> {
    /// Why no hull may be over `p`, seen from a boat floating at `level`.
    fn blocked(&self, p: V2, level: f32) -> bool {
        let s = self.water.sample(p[0], p[1]);
        !s.wet()
            || s.depth() < DEPTH
            || (s.level - level).abs() > LEVEL_STEP
            || self.decks.too_low(p, level)
            || self.solids.is_some_and(|w| w.walls.inside(p))
    }

    /// Water level under the middle of the hull; NAN on land.
    fn level(&self, at: V2) -> f32 {
        self.water.sample(at[0], at[1]).level
    }

    /// Number of hull points that lie where they must not.
    pub fn stuck(&self, at: V2, yaw: f32) -> usize {
        let level = self.level(at);
        if level.is_nan() {
            return usize::MAX;
        }
        probes()
            .filter(|l| self.blocked(world(at, yaw, *l), level))
            .count()
    }

    /// The hull fits here: water all around, nothing in the way.
    pub fn fits(&self, at: V2, yaw: f32) -> bool {
        self.stuck(at, yaw) == 0 && self.bumped(at, yaw).is_none()
    }

    /// Way out of piers, posts and other boats (direction, depth).
    fn bumped(&self, at: V2, yaw: f32) -> Option<(V2, f32)> {
        let level = self.level(at);
        let thing = self.solids.and_then(|s| {
            s.bump_tall(at, yaw, HALF, level - DRAUGHT, DRAUGHT + AIR)
                .map(|b| (b.n, b.out[0].hypot(b.out[1])))
        });
        self.boats
            .iter()
            .filter_map(|b| overlap_sized(at, yaw, HALF, [b[0], b[1]], b[2], HALF))
            .chain(thing)
            .filter(|h| h.1 > 1e-3)
            .max_by(|a, b| a.1.total_cmp(&b.1))
    }

    /// Way off the shore for the hull point `p`: direction and distance to free water.
    fn off_shore(&self, p: V2, level: f32) -> Option<(V2, f32)> {
        for d in [0.06, 0.15, 0.35, 0.8, 1.6] {
            let mut n = [0.0f32; 2];
            for k in 0..16 {
                let a = k as f32 * std::f32::consts::TAU / 16.0;
                let q = [p[0] + a.sin() * d, p[1] + a.cos() * d];
                if !self.blocked(q, level) {
                    n = [n[0] + a.sin(), n[1] + a.cos()];
                }
            }
            let l = n[0].hypot(n[1]);
            if l > 0.1 {
                return Some(([n[0] / l, n[1] / l], d));
            }
        }
        None
    }

    /// The deepest obstacle of the hull: direction out and distance.
    fn obstacle(&self, at: V2, yaw: f32) -> Option<(V2, f32)> {
        if let Some(hit) = self.bumped(at, yaw) {
            return Some(hit);
        }
        let level = self.level(at);
        probes()
            .map(|l| world(at, yaw, l))
            .filter(|p| self.blocked(*p, level))
            .filter_map(|p| self.off_shore(p, level))
            .max_by(|a, b| a.1.total_cmp(&b.1))
    }

    /// Moves `boat` for `dt` s with its velocity and turn rate; it slides along what is in the
    /// way. Returns the speed (m/s) of the hardest knock, 0 without one.
    pub fn advance(&self, boat: &mut Boat, dt: f32) -> f32 {
        let way = boat.vel[0].hypot(boat.vel[1]) * dt;
        let swing = boat.spin.abs() * HALF[1] * dt;
        let n = ((way.max(swing) / STEP).ceil() as usize).clamp(1, 12);
        let part = dt / n as f32;
        (0..n).fold(0.0, |hard, _| hard.max(self.part(boat, part)))
    }

    fn part(&self, boat: &mut Boat, dt: f32) -> f32 {
        let (from, yaw) = (boat.at, boat.yaw);
        let was = self.stuck(from, yaw);
        let to = [from[0] + boat.vel[0] * dt, from[1] + boat.vel[1] * dt];
        let mut hard = 0.0;
        for turned in [yaw + boat.spin * dt, yaw] {
            let mut at = to;
            let mut hits: Vec<V2> = Vec::new();
            for _ in 0..8 {
                let Some((n, d)) = self.obstacle(at, turned) else {
                    break;
                };
                at = [at[0] + n[0] * (d + 0.002), at[1] + n[1] * (d + 0.002)];
                hits.push(n);
            }
            for n in &hits {
                hard = f32::max(hard, knock(boat, *n));
            }
            // Pushed aside, never thrown: a wedged hull stays where it was.
            let far = (at[0] - to[0]).hypot(at[1] - to[1]) > 2.0;
            let stuck = self.stuck(at, turned);
            let free = stuck == 0 && self.bumped(at, turned).is_none();
            if !far && (free || was > 0 && stuck != usize::MAX && stuck <= was) {
                (boat.at, boat.yaw) = (at, turned);
                return hard;
            }
        }
        boat.vel = [0.0; 2];
        boat.spin = 0.0;
        hard
    }
}

/// Takes the speed into an obstacle with outward normal `n` away; returns it.
fn knock(boat: &mut Boat, n: V2) -> f32 {
    let into = -(boat.vel[0] * n[0] + boat.vel[1] * n[1]);
    if into <= 0.0 {
        return 0.0;
    }
    let k = into * (1.0 + BOUNCE);
    boat.vel = [
        (boat.vel[0] + n[0] * k) * SCRAPE,
        (boat.vel[1] + n[1] * k) * SCRAPE,
    ];
    boat.spin *= 0.8;
    into
}
