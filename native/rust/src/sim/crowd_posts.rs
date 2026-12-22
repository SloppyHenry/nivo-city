//! Trees and lamps the dogs mark ([`super::crowd_dogs`]), in cells for a quick search.

use std::collections::HashMap;

use super::crowd_social::{dot, sub};

/// Cell size (m) of the search grid.
const CELL: f32 = 4.0;

/// Trees and lamps the dogs can mark, in cells for a quick search.
#[derive(Default)]
pub struct Posts {
    pub points: Vec<[f32; 2]>,
    cells: HashMap<(i32, i32), Vec<i32>>,
}

impl Posts {
    pub fn new(points: Vec<[f32; 2]>) -> Self {
        let mut cells: HashMap<(i32, i32), Vec<i32>> = HashMap::new();
        for (k, p) in points.iter().enumerate() {
            cells.entry(cell(*p)).or_default().push(k as i32);
        }
        Self { points, cells }
    }

    /// Nearest post within `range` of `at`; -1 if none.
    pub(super) fn near(&self, at: [f32; 2], range: f32) -> i32 {
        let (cx, cz) = cell(at);
        let mut best = (-1, range * range);
        for dx in -1..=1 {
            for dz in -1..=1 {
                for &k in self.cells.get(&(cx + dx, cz + dz)).into_iter().flatten() {
                    let d = sub(self.points[k as usize], at);
                    if dot(d, d) < best.1 {
                        best = (k, dot(d, d));
                    }
                }
            }
        }
        best.0
    }

    /// All points within `range` (at most the cell size) of `at`.
    pub fn within(&self, at: [f32; 2], range: f32) -> impl Iterator<Item = [f32; 2]> + '_ {
        self.ids_within(at, range).map(|k| self.points[k as usize])
    }

    /// Like [`Self::within`], the numbers of the points.
    pub fn ids_within(&self, at: [f32; 2], range: f32) -> impl Iterator<Item = i32> + '_ {
        let (cx, cz) = cell(at);
        (-1..=1)
            .flat_map(move |dx| (-1..=1).map(move |dz| (cx + dx, cz + dz)))
            .flat_map(move |c| self.cells.get(&c).into_iter().flatten())
            .copied()
            .filter(move |&k| {
                let d = sub(self.points[k as usize], at);
                dot(d, d) < range * range
            })
    }
}

fn cell(p: [f32; 2]) -> (i32, i32) {
    ((p[0] / CELL).floor() as i32, (p[1] / CELL).floor() as i32)
}
