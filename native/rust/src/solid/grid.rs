//! The grid of solid things and what moves against it: a figure (circle) that slides along
//! them, and a car (box) that is stopped by them.

use std::collections::HashMap;

use crate::sim::traffic_wreck::overlap_sized;
use crate::sim::walls::Walls;

use super::shapes::Piece;

/// Grid cell (m).
const CELL: f32 = 8.0;
/// Height (m) of a figure and of a car: what hangs higher does not block.
const FIGURE: f32 = 1.7;
const CAR: f32 = 1.3;
/// Longest single step of a figure (m); less than its radius, so nothing is jumped over.
const STEP: f32 = 0.15;
/// Overlap (m) that still counts as free.
pub const SLACK: f32 = 0.01;
/// Things up to this half size (m) are walked around when met head-on.
const SMALL: f32 = 0.6;
/// Half width and half length (m) of a standing or driving car against a figure.
pub const CAR_HALF: [f32; 2] = [0.95, 2.05];

pub type V2 = [f32; 2];

pub fn dot(a: V2, b: V2) -> f32 {
    a[0] * b[0] + a[1] * b[1]
}

pub fn sub(a: V2, b: V2) -> V2 {
    [a[0] - b[0], a[1] - b[1]]
}

pub fn along(a: V2, n: V2, k: f32) -> V2 {
    [a[0] + n[0] * k, a[1] + n[1] * k]
}

/// A box (or circle with `half[1]` = 0) turned by `yaw`; its foot runs from height `y[0]` at
/// its back to `y[1]` at its front, and it is `top` high.
#[derive(Clone, Copy, Debug)]
pub struct Solid {
    pub at: V2,
    pub yaw: f32,
    pub half: V2,
    pub y: V2,
    pub top: f32,
}

/// Contact of a figure: direction out of the thing, depth, and its half size.
#[derive(Clone, Copy, Debug)]
pub struct Touch {
    pub n: V2,
    pub depth: f32,
    pub size: f32,
}

/// What a car ran into: the way out, the direction out of the deepest thing, where it touched.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Bump {
    pub out: V2,
    pub n: V2,
    pub at: V2,
}

impl Solid {
    /// A standing or driving car as an obstacle, at any height.
    pub fn car(at: V2, yaw: f32) -> Self {
        Solid {
            at,
            yaw,
            half: CAR_HALF,
            y: [-1e6; 2],
            top: 2e6,
        }
    }

    fn axes(&self) -> [V2; 2] {
        let (s, c) = self.yaw.sin_cos();
        [[c, -s], [s, c]]
    }

    fn local(&self, p: V2) -> V2 {
        let (d, ax) = (sub(p, self.at), self.axes());
        [dot(d, ax[0]), dot(d, ax[1])]
    }

    /// Whether a body from height `y` to `y + tall` standing at `p` meets it at all.
    fn level(&self, p: V2, y: f32, tall: f32) -> bool {
        let t = if self.half[1] > 0.0 {
            (self.local(p)[1] / self.half[1] * 0.5 + 0.5).clamp(0.0, 1.0)
        } else {
            0.5
        };
        let foot = self.y[0] + (self.y[1] - self.y[0]) * t;
        y < foot + self.top && y + tall > foot
    }

    /// Contact with a circle of radius `r` at `p`.
    pub fn touch(&self, p: V2, r: f32) -> Option<Touch> {
        let size = self.half[0].max(self.half[1]);
        let l = self.local(p);
        let ax = self.axes();
        let world = |v: V2| {
            [
                ax[0][0] * v[0] + ax[1][0] * v[1],
                ax[0][1] * v[0] + ax[1][1] * v[1],
            ]
        };
        let (near, reach) = if self.half[1] > 0.0 {
            let c = [0, 1].map(|k| l[k].clamp(-self.half[k], self.half[k]));
            (c, r)
        } else {
            ([0.0; 2], r + self.half[0])
        };
        let off = sub(l, near);
        let d = dot(off, off).sqrt();
        if d >= reach {
            return None;
        }
        if d > 1e-5 {
            let n = world([off[0] / d, off[1] / d]);
            return Some(Touch {
                n,
                depth: reach - d,
                size,
            });
        }
        // Inside: out over the nearest side.
        let k = usize::from(self.half[1] - l[1].abs() < self.half[0] - l[0].abs());
        let mut n = [0.0; 2];
        n[k] = if l[k] < 0.0 { -1.0 } else { 1.0 };
        let depth = if self.half[1] > 0.0 {
            self.half[k] - l[k].abs() + r
        } else {
            reach
        };
        Some(Touch {
            n: world(n),
            depth,
            size,
        })
    }

    /// Way out for a car box at `at`: direction, depth and the touching point.
    fn bump(&self, at: V2, yaw: f32, half: V2) -> Option<(V2, f32, V2)> {
        let car = Solid {
            at,
            yaw,
            half,
            y: [0.0; 2],
            top: 1.0,
        };
        let near = |p: V2| {
            let (l, ax) = (car.local(p), car.axes());
            let c = [0, 1].map(|k| l[k].clamp(-half[k], half[k]));
            along(along(at, ax[0], c[0]), ax[1], c[1])
        };
        if self.half[1] > 0.0 {
            let (n, depth) = overlap_sized(at, yaw, half, self.at, self.yaw, self.half)?;
            // The part of the thing next to the car: on a long wall not its middle.
            let (l, ax) = (self.local(at), self.axes());
            let c = [0, 1].map(|k| l[k].clamp(-self.half[k], self.half[k]));
            let p = along(along(self.at, ax[0], c[0]), ax[1], c[1]);
            return Some((n, depth, near(p)));
        }
        let t = car.touch(self.at, self.half[0])?;
        Some(([-t.n[0], -t.n[1]], t.depth, near(self.at)))
    }

    /// Circles (x, z, radius) that cover it, for whoever only knows points.
    pub fn points(&self) -> Vec<[f32; 3]> {
        if self.half[1] <= 0.0 {
            return vec![[self.at[0], self.at[1], self.half[0]]];
        }
        let ax = self.axes();
        let r = self.half[0].min(self.half[1]).clamp(0.05, 0.5);
        let n = self
            .half
            .map(|h| (((h - r) / (r + 0.2)).ceil() as i32).max(0));
        let mut out = Vec::new();
        for i in -n[0]..=n[0] {
            for j in -n[1]..=n[1] {
                let l = [(i, 0), (j, 1)]
                    .map(|(v, k): (i32, usize)| v as f32 / n[k].max(1) as f32 * (self.half[k] - r));
                let p = along(along(self.at, ax[0], l[0]), ax[1], l[1]);
                out.push([p[0], p[1], r]);
            }
        }
        out
    }

    fn reach(&self) -> f32 {
        self.half[0].hypot(self.half[1])
    }
}

/// Radius of a body against buildings and against everything else (m).
#[derive(Clone, Copy, Debug)]
pub struct Figure {
    pub wall: f32,
    pub thing: f32,
}

#[derive(Default)]
pub struct Solids {
    pub things: Vec<Solid>,
    pub walls: Walls,
    cells: HashMap<(i32, i32), Vec<u32>>,
}

fn cell(v: f32) -> i32 {
    (v / CELL).floor() as i32
}

impl Solids {
    pub fn add(&mut self, s: Solid) {
        let id = self.things.len() as u32;
        let ax = s.axes();
        let r = if s.half[1] > 0.0 {
            [0, 1].map(|k| ax[0][k].abs() * s.half[0] + ax[1][k].abs() * s.half[1])
        } else {
            [s.half[0]; 2]
        };
        for cx in cell(s.at[0] - r[0])..=cell(s.at[0] + r[0]) {
            for cz in cell(s.at[1] - r[1])..=cell(s.at[1] + r[1]) {
                self.cells.entry((cx, cz)).or_default().push(id);
            }
        }
        self.things.push(s);
    }

    /// Adds the outline `pieces` of a model standing at `at` (height `y`), turned by `yaw`,
    /// `scale` across (x negative = mirrored) and `top` high in the world.
    pub fn add_model(&mut self, pieces: &[Piece], at: V2, y: f32, yaw: f32, scale: V2, top: f32) {
        let (s, c) = yaw.sin_cos();
        for p in pieces {
            let l = [p.at[0] * scale[0], p.at[1] * scale[1]];
            let round = p.half[1] <= 0.0;
            self.add(Solid {
                at: [at[0] + c * l[0] + s * l[1], at[1] - s * l[0] + c * l[1]],
                yaw,
                half: [
                    p.half[0] * scale[0].abs(),
                    if round {
                        0.0
                    } else {
                        p.half[1] * scale[1].abs()
                    },
                ],
                y: [y; 2],
                top,
            });
        }
    }

    /// Adds a wall or railing along `pts` (x, y, z), `half` thick to each side.
    pub fn add_line(&mut self, pts: &[[f32; 3]], half: f32, top: f32) {
        for w in pts.windows(2) {
            let (a, b) = (w[0], w[1]);
            let d = [b[0] - a[0], b[2] - a[2]];
            let l = d[0].hypot(d[1]);
            if l > 1e-3 {
                self.add(Solid {
                    at: [(a[0] + b[0]) * 0.5, (a[2] + b[2]) * 0.5],
                    yaw: d[0].atan2(d[1]),
                    half: [half, l * 0.5 + half],
                    y: [a[1], b[1]],
                    top,
                });
            }
        }
    }

    /// Things in the cells within `r` of `p` (some may come twice).
    fn near(&self, p: V2, r: f32) -> impl Iterator<Item = &Solid> {
        let (x, z) = (
            cell(p[0] - r)..=cell(p[0] + r),
            cell(p[1] - r)..=cell(p[1] + r),
        );
        x.flat_map(move |cx| z.clone().map(move |cz| (cx, cz)))
            .flat_map(|c| self.cells.get(&c).into_iter().flatten())
            .map(|&id| &self.things[id as usize])
    }

    /// Deepest contact of a figure at `p` (feet at `y`) with things, `cars` and buildings.
    pub fn deepest(&self, p: V2, y: f32, f: Figure, cars: &[Solid]) -> Option<Touch> {
        let mut best = self
            .near(p, f.thing)
            .chain(cars)
            .filter(|s| s.level(p, y, FIGURE))
            .filter_map(|s| s.touch(p, f.thing))
            .max_by(|a, b| a.depth.total_cmp(&b.depth));
        // Searched wider than the body: a point that got inside still finds its way out.
        if let Some((n, d)) = self.walls.nearest(p, f.wall + 2.0)
            && f.wall - d > best.map_or(0.0, |b| b.depth)
        {
            best = Some(Touch {
                n,
                depth: f.wall - d,
                size: f32::MAX,
            });
        }
        best
    }

    /// `p` pushed out of everything; the flag tells whether it is free now.
    pub fn settle(&self, p: V2, y: f32, f: Figure, cars: &[Solid]) -> (V2, bool, Option<Touch>) {
        let (mut q, mut last) = (p, None);
        for _ in 0..8 {
            match self.deepest(q, y, f, cars) {
                Some(t) if t.depth > SLACK * 0.5 => {
                    q = along(q, t.n, t.depth);
                    last = Some(t);
                }
                _ => return (q, true, last),
            }
        }
        let free = self.deepest(q, y, f, cars).is_none_or(|t| t.depth <= SLACK);
        (q, free, last)
    }

    /// A figure walking from `from` towards `to`: slides along what is in the way and around
    /// small things. Somebody already wedged in walks freely, so nobody is ever locked up.
    pub fn walk(&self, from: V2, to: V2, y: f32, f: Figure, cars: &[Solid]) -> V2 {
        let d = sub(to, from);
        let len = dot(d, d).sqrt();
        let steps = ((len / STEP).ceil() as usize).clamp(1, 64);
        let step = [d[0] / steps as f32, d[1] / steps as f32];
        let mut at = from;
        let mut wedged = !self.settle(from, y, f, cars).1;
        for _ in 0..steps {
            let want = along(at, step, 1.0);
            let (mut q, free, hit) = self.settle(want, y, f, cars);
            if !free {
                if wedged {
                    at = want;
                }
                continue;
            }
            wedged = false;
            if let Some(t) = hit
                && t.size < SMALL
            {
                q = self.around(at, step, t, y, f, cars).unwrap_or(q);
            }
            at = q;
        }
        at
    }

    /// Met a post nearly head-on: step sideways around it instead of stopping dead.
    fn around(&self, at: V2, step: V2, t: Touch, y: f32, f: Figure, cars: &[Solid]) -> Option<V2> {
        let len = dot(step, step).sqrt();
        if -dot(step, t.n) < len * 0.7 {
            return None;
        }
        let side = [-t.n[1], t.n[0]];
        let k = if dot(step, side) < 0.0 { -1.0 } else { 1.0 };
        let (q, free, _) = self.settle(along(at, side, k * len * 0.7), y, f, cars);
        free.then_some(q)
    }

    /// A car box in the way of something: how it gets out and what it hit; None if free.
    pub fn bump(&self, at: V2, yaw: f32, half: V2, y: f32) -> Option<Bump> {
        self.bump_tall(at, yaw, half, y, CAR)
    }

    /// [`Self::bump`] for a body `tall` m high.
    pub fn bump_tall(&self, at: V2, yaw: f32, half: V2, y: f32, tall: f32) -> Option<Bump> {
        let (mut p, mut first) = (at, None::<(V2, f32, V2)>);
        for _ in 0..4 {
            let deep = self
                .near(p, half[0].hypot(half[1]))
                .filter(|s| {
                    let d = sub(s.at, p);
                    let r = s.reach() + half[0].hypot(half[1]);
                    dot(d, d) < r * r && s.level(p, y, tall)
                })
                .filter_map(|s| s.bump(p, yaw, half))
                .max_by(|a, b| a.1.total_cmp(&b.1));
            let Some(hit) = deep else { break };
            p = along(p, hit.0, hit.1 + 1e-3);
            if first.is_none_or(|f| f.1 < hit.1) {
                first = Some(hit);
            }
        }
        first.map(|(n, _, touch)| Bump {
            out: sub(p, at),
            n,
            at: touch,
        })
    }
}
