//! Floors above each other that cars and people use: the levels, ramps and stairs of car parks.
//! Floors and walls come from the models' collision meshes (`parking_decks.json`, written by
//! `tools/dev/parking_decks.py`), so server and game know the same without loading a model.

mod node;
#[cfg(test)]
mod tests;

use std::collections::{BTreeMap, HashMap};
use std::sync::OnceLock;

use serde::Deserialize;

const DATA: &str = include_str!("parking_decks.json");
/// Grid cell (m).
const CELL: f32 = 4.0;
/// Edge tolerance of the triangles (barycentric).
const EDGE: f32 = 1e-3;
/// The file has the walls this much (m) lower than they are, so that a low edge is a step.
const STEP: f32 = 0.35;
/// Thickness (m) of a floor for the camera.
const SLAB: f32 = 0.3;

pub type V3 = [f32; 3];

#[derive(Deserialize)]
struct Raw {
    boden: Vec<i32>,
    waende: Vec<i32>,
    dinge: BTreeMap<String, Vec<i32>>,
}

/// An upright face from `a` to `b` (x, z), from height `foot` to `top`.
#[derive(Clone, Copy, Debug)]
pub struct Wall {
    pub a: [f32; 2],
    pub b: [f32; 2],
    pub foot: f32,
    pub top: f32,
}

/// Floors and walls of one model in its own frame.
pub struct Shape {
    pub floors: Vec<[V3; 3]>,
    pub walls: Vec<Wall>,
    /// Things outdoors by model: place and turn (degrees) of each.
    pub things: BTreeMap<String, Vec<(V3, f32)>>,
}

/// Shape of `model` ("group/name"), None if it has no floors of its own.
pub fn shape(model: &str) -> Option<&'static Shape> {
    static ALL: OnceLock<HashMap<String, Shape>> = OnceLock::new();
    ALL.get_or_init(|| {
        let raw: HashMap<String, Raw> = serde_json::from_str(DATA).unwrap_or_default();
        raw.into_iter().map(|(k, r)| (k, Shape::from(&r))).collect()
    })
    .get(model)
}

impl From<&Raw> for Shape {
    fn from(raw: &Raw) -> Shape {
        let m = |v: i32| v as f32 * 0.01;
        let floors = raw.boden.as_chunks::<9>().0.iter();
        let walls = raw.waende.as_chunks::<6>().0.iter();
        Shape {
            floors: floors
                .map(|t| [0, 3, 6].map(|i| [m(t[i]), m(t[i + 1]), m(t[i + 2])]))
                .collect(),
            walls: walls
                .map(|w| Wall {
                    a: [m(w[0]), m(w[1])],
                    b: [m(w[2]), m(w[3])],
                    foot: m(w[4]),
                    top: m(w[5]),
                })
                .collect(),
            things: raw
                .dinge
                .iter()
                .map(|(name, list)| {
                    let at = list.as_chunks::<4>().0.iter();
                    let at = at.map(|t| ([m(t[0]), m(t[1]), m(t[2])], t[3] as f32));
                    (name.clone(), at.collect())
                })
                .collect(),
        }
    }
}

/// Where a model stands: only turned around y.
#[derive(Clone, Copy, Debug)]
pub struct Place {
    pub at: V3,
    pub sin: f32,
    pub cos: f32,
}

impl Place {
    pub fn new(at: V3, yaw: f32) -> Place {
        let (sin, cos) = yaw.sin_cos();
        Place { at, sin, cos }
    }

    pub fn flat(&self, p: [f32; 2]) -> [f32; 2] {
        [
            self.at[0] + self.cos * p[0] + self.sin * p[1],
            self.at[2] - self.sin * p[0] + self.cos * p[1],
        ]
    }

    fn world(&self, p: V3) -> V3 {
        let [x, z] = self.flat([p[0], p[2]]);
        [x, self.at[1] + p[1], z]
    }
}

/// All floors and walls of the car parks on a map.
#[derive(Default)]
pub struct Decks {
    floors: Vec<[V3; 3]>,
    pub walls: Vec<Wall>,
    floor_cells: HashMap<(i32, i32), Vec<u32>>,
    wall_cells: HashMap<(i32, i32), Vec<u32>>,
}

fn cell(v: f32) -> i32 {
    (v / CELL).floor() as i32
}

/// Puts `id` into all cells the box around `pts` (x, z) touches.
fn sort_in(cells: &mut HashMap<(i32, i32), Vec<u32>>, id: usize, pts: &[[f32; 2]]) {
    let range = |k: usize| {
        let lo = pts.iter().map(|p| p[k]).fold(f32::MAX, f32::min);
        let hi = pts.iter().map(|p| p[k]).fold(f32::MIN, f32::max);
        cell(lo - 0.01)..=cell(hi + 0.01)
    };
    for x in range(0) {
        for z in range(1) {
            cells.entry((x, z)).or_default().push(id as u32);
        }
    }
}

impl Decks {
    /// Adds the floors and walls of `model` at `place`; false if it has none.
    pub fn add(&mut self, model: &str, place: Place) -> bool {
        let Some(shape) = shape(model) else {
            return false;
        };
        for t in &shape.floors {
            let t = t.map(|p| place.world(p));
            sort_in(
                &mut self.floor_cells,
                self.floors.len(),
                &t.map(|p| [p[0], p[2]]),
            );
            self.floors.push(t);
        }
        for w in &shape.walls {
            let (a, b) = (place.flat(w.a), place.flat(w.b));
            sort_in(&mut self.wall_cells, self.walls.len(), &[a, b]);
            self.walls.push(Wall {
                a,
                b,
                foot: place.at[1] + w.foot,
                top: place.at[1] + w.top,
            });
        }
        true
    }

    /// Highest floor at (x, z) between `near - down` and `near + up`.
    pub fn height(&self, x: f32, z: f32, near: f32, up: f32, down: f32) -> Option<f32> {
        self.at(x, z)
            .filter(|y| (near - down..=near + up).contains(y))
            .max_by(f32::total_cmp)
    }

    /// Heights of all floors at (x, z).
    fn at(&self, x: f32, z: f32) -> impl Iterator<Item = f32> {
        let ids = self.floor_cells.get(&(cell(x), cell(z)));
        ids.into_iter()
            .flatten()
            .filter_map(move |&i| on_triangle(&self.floors[i as usize], x, z))
    }

    /// Share of the way from `from` to `to` that is free of walls and floors, 1 = all of it.
    pub fn free_share(&self, from: V3, to: V3) -> f32 {
        let d = [0, 1, 2].map(|k| to[k] - from[k]);
        let steps = ((d[0].hypot(d[2]) / (CELL * 0.5)).ceil() as usize).clamp(1, 64);
        let mut share = 1.0f32;
        for i in 0..=steps {
            let t = i as f32 / steps as f32;
            let c = (cell(from[0] + d[0] * t), cell(from[2] + d[2] * t));
            for &w in self.wall_cells.get(&c).into_iter().flatten() {
                share = share.min(self.walls[w as usize].hit(from, d).unwrap_or(1.0));
            }
            for &f in self.floor_cells.get(&c).into_iter().flatten() {
                share = share.min(through_floor(&self.floors[f as usize], from, d).unwrap_or(1.0));
            }
        }
        share
    }
}

impl Wall {
    fn hit(&self, from: V3, d: V3) -> Option<f32> {
        let e = [self.b[0] - self.a[0], self.b[1] - self.a[1]];
        let det = d[0] * e[1] - d[2] * e[0];
        if det.abs() < 1e-6 {
            return None;
        }
        let r = [self.a[0] - from[0], self.a[1] - from[2]];
        let t = (r[0] * e[1] - r[1] * e[0]) / det;
        let u = (r[0] * d[2] - r[1] * d[0]) / det;
        let y = from[1] + d[1] * t;
        let inside = (0.0..=1.0).contains(&t) && (0.0..=1.0).contains(&u);
        (inside && y > self.foot && y < self.top + STEP).then_some(t)
    }
}

/// Height of the triangle plane at (x, z); None outside.
fn on_triangle(t: &[V3; 3], x: f32, z: f32) -> Option<f32> {
    let [a, b, c] = t;
    let det = (b[2] - c[2]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[2] - c[2]);
    if det.abs() < 1e-9 {
        return None;
    }
    let u = ((b[2] - c[2]) * (x - c[0]) + (c[0] - b[0]) * (z - c[2])) / det;
    let v = ((c[2] - a[2]) * (x - c[0]) + (a[0] - c[0]) * (z - c[2])) / det;
    let inside = u >= -EDGE && v >= -EDGE && u + v <= 1.0 + EDGE;
    inside.then(|| u * a[1] + v * b[1] + (1.0 - u - v) * c[1])
}

/// Where the way passes the floor from above, or its underside from below.
fn through_floor(t: &[V3; 3], from: V3, d: V3) -> Option<f32> {
    let lift = if d[1] > 0.0 { -SLAB } else { 0.0 };
    // Height above the plane is linear along the way: two samples of the plane give the crossing.
    let plane = |p: V3| {
        let [a, b, c] = t;
        let (e, f) = (
            [0, 1, 2].map(|k| b[k] - a[k]),
            [0, 1, 2].map(|k| c[k] - a[k]),
        );
        let n = [
            e[1] * f[2] - e[2] * f[1],
            e[2] * f[0] - e[0] * f[2],
            e[0] * f[1] - e[1] * f[0],
        ];
        let drop = (n[0] * (p[0] - a[0]) + n[2] * (p[2] - a[2])) / n[1];
        (n[1].abs() > 1e-9).then_some(p[1] - (a[1] + lift - drop))
    };
    let (h0, h1) = (plane(from)?, plane([0, 1, 2].map(|k| from[k] + d[k]))?);
    if (h0 > 0.0) == (h1 > 0.0) || (h0 < 0.0) != (d[1] > 0.0) {
        return None;
    }
    let s = h0 / (h0 - h1);
    on_triangle(t, from[0] + d[0] * s, from[2] + d[2] * s).map(|_| s)
}
