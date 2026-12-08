//! Spatial grid over the doors of all enterable buildings.

use std::collections::HashMap;

const CELL: f64 = 40.0;

/// Door of building `id` at (x, z).
type Door = (i32, f64, f64);

#[derive(Default)]
pub struct Grid {
    cells: HashMap<(i32, i32), Vec<Door>>,
}

fn cell(v: f64) -> i32 {
    (v / CELL).floor() as i32
}

impl Grid {
    pub fn insert(&mut self, id: i32, x: f64, z: f64) {
        self.cells
            .entry((cell(x), cell(z)))
            .or_default()
            .push((id, x, z));
    }

    /// Ids within `radius` of (x, z), nearest first.
    pub fn near(&self, x: f64, z: f64, radius: f64) -> Vec<i32> {
        let mut found: Vec<(f64, i32)> = Vec::new();
        for cx in cell(x - radius)..=cell(x + radius) {
            for cz in cell(z - radius)..=cell(z + radius) {
                for &(id, px, pz) in self.cells.get(&(cx, cz)).into_iter().flatten() {
                    let d = (px - x).hypot(pz - z);
                    if d <= radius {
                        found.push((d, id));
                    }
                }
            }
        }
        found.sort_by(|a, b| a.0.total_cmp(&b.0).then(a.1.cmp(&b.1)));
        found.into_iter().map(|(_, id)| id).collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn nearest_first_across_cells() {
        let mut g = Grid::default();
        g.insert(0, 45.0, 0.0);
        g.insert(1, -3.0, 0.0);
        g.insert(2, 500.0, 0.0);
        assert_eq!(g.near(0.0, 0.0, 60.0), vec![1, 0]);
        assert!(g.near(0.0, 300.0, 60.0).is_empty());
    }
}
