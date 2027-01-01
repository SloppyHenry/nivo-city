//! The steps of all placed houses, found by place through a grid.

use std::collections::HashMap;

/// Edge of a grid cell (m).
const CELL: f32 = 8.0;
/// Highest step the figure walks up onto (m), as for decks.
const STEP_UP: f32 = 0.6;
/// A step far below the feet is another level (a bridge above the house).
const BELOW: f32 = 2.5;

/// A house as it stands: origin and the images of its x and z axes (xz).
pub struct Place {
    pub origin: [f32; 3],
    pub x_axis: [f32; 2],
    pub z_axis: [f32; 2],
}

struct Step {
    origin: [f32; 2],
    x_axis: [f32; 2],
    z_axis: [f32; 2],
    rect: [f32; 4],
    y: f32,
}

#[derive(Default)]
pub struct Steps {
    steps: Vec<Step>,
    cells: HashMap<(i32, i32), Vec<u32>>,
}

impl Steps {
    pub fn add(&mut self, place: &Place, rect: [f32; 5]) {
        let [x0, z0, x1, z1, y] = rect;
        let o = [place.origin[0], place.origin[2]];
        let (ax, az) = (place.x_axis, place.z_axis);
        let (mut lo, mut hi) = ([f32::MAX; 2], [f32::MIN; 2]);
        for (x, z) in [(x0, z0), (x1, z0), (x0, z1), (x1, z1)] {
            for i in 0..2 {
                let p = o[i] + ax[i] * x + az[i] * z;
                lo[i] = lo[i].min(p);
                hi[i] = hi[i].max(p);
            }
        }
        let id = self.steps.len() as u32;
        self.steps.push(Step {
            origin: o,
            x_axis: ax,
            z_axis: az,
            rect: [x0, z0, x1, z1],
            y: place.origin[1] + y,
        });
        for cx in cell(lo[0])..=cell(hi[0]) {
            for cz in cell(lo[1])..=cell(hi[1]) {
                self.cells.entry((cx, cz)).or_default().push(id);
            }
        }
    }

    pub fn height_at(&self, x: f32, z: f32, near: f32) -> Option<f32> {
        let ids = self.cells.get(&(cell(x), cell(z)))?;
        let (lo, hi) = if near.is_finite() {
            (near - BELOW, near + STEP_UP)
        } else {
            (f32::MIN, f32::MAX)
        };
        ids.iter()
            .map(|&i| &self.steps[i as usize])
            .filter(|s| s.y >= lo && s.y <= hi && s.covers(x, z))
            .map(|s| s.y)
            .reduce(f32::max)
    }
}

impl Step {
    fn covers(&self, x: f32, z: f32) -> bool {
        let d = [x - self.origin[0], z - self.origin[1]];
        let u = d[0] * self.x_axis[0] + d[1] * self.x_axis[1];
        let v = d[0] * self.z_axis[0] + d[1] * self.z_axis[1];
        u >= self.rect[0] && u <= self.rect[2] && v >= self.rect[1] && v <= self.rect[3]
    }
}

fn cell(v: f32) -> i32 {
    (v / CELL).floor() as i32
}

#[cfg(test)]
mod tests {
    use super::{Place, Steps};

    #[test]
    fn a_turned_house_carries_its_step_along() {
        let mut steps = Steps::default();
        // A quarter turn: model x points to world -z, model z to world x.
        let place = Place {
            origin: [100.0, 30.0, 50.0],
            x_axis: [0.0, -1.0],
            z_axis: [1.0, 0.0],
        };
        steps.add(&place, [-2.8, -4.9, -1.2, -4.4, 0.25]);
        assert_eq!(steps.height_at(95.4, 52.0, 30.0), Some(30.25));
        assert_eq!(steps.height_at(98.0, 52.0, 30.0), None);
        assert_eq!(steps.height_at(95.4, 52.0, 20.0), None); // far below the step
    }
}
