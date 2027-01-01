//! Grid of the lights around every place of the city, as rows of numbers for a texture.

/// Edge length of a cell (m) and lights per cell, as in `street_light.gdshaderinc`.
pub const CELL: f32 = 8.0;
pub const PER_CELL: usize = 8;
/// Texels per light, numbers per texel, texels per row.
pub const TEXELS: usize = 3;
const PARTS: usize = 4;
pub const WIDTH: usize = 1024;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    /// Shines down from a head, round.
    Lamp = 0,
    /// A bright bar on a wall: a sign or a tube.
    Tube = 1,
    /// A pane or an open door with a bright room behind it.
    Opening = 2,
}

#[derive(Clone, Copy, Debug)]
pub struct Light {
    pub kind: Kind,
    /// Foot of the light on the ground (lamp) or of the wall below it.
    pub at: [f32; 3],
    /// 24 bits, as shown (sRGB).
    pub color: u32,
    /// Out of the wall (x, z); unused by lamps.
    pub face: [f32; 2],
    pub strength: f32,
    /// Half its length along the wall (m).
    pub half: f32,
    /// Lower and upper edge above the foot (m).
    pub y: [f32; 2],
    /// Beyond this distance on the ground (m) nothing of it is seen.
    pub reach: f32,
}

impl Light {
    /// Smallest rectangle around all it lights: low x, low z, high x, high z.
    fn area(&self) -> [f32; 4] {
        let along = [
            self.face[1].abs() * self.half,
            self.face[0].abs() * self.half,
        ];
        let [x, _, z] = self.at;
        let (a, b) = (along[0] + self.reach, along[1] + self.reach);
        [x - a, z - b, x + a, z + b]
    }

    /// How much of it arrives around `p`: decides who stays in a crowded cell.
    fn weight(&self, p: [f32; 2]) -> f32 {
        let d = (self.at[0] - p[0]).hypot(self.at[2] - p[1]);
        self.strength / (1.0 + (d - self.half).max(0.0))
    }

    fn write(&self) -> [f32; TEXELS * PARTS] {
        let [x, y, z] = self.at;
        let kind = f32::from(self.kind as u8);
        #[rustfmt::skip]
        let row = [
            x, y, z, self.color as f32,
            kind, self.face[0], self.face[1], self.strength,
            self.half, self.y[0], self.y[1], self.reach,
        ];
        row
    }
}

#[derive(Default)]
pub struct Grid {
    /// Low corner (x, z).
    pub corner: [f32; 2],
    /// Columns and rows of cells.
    pub size: [usize; 2],
    /// Rows of [`WIDTH`] texels: first, one per cell with the place of its list and its length.
    pub data: Vec<f32>,
}

impl Grid {
    pub fn of(lights: &[Light]) -> Self {
        let Some(area) = lights.iter().map(Light::area).reduce(|a, b| {
            [
                a[0].min(b[0]),
                a[1].min(b[1]),
                a[2].max(b[2]),
                a[3].max(b[3]),
            ]
        }) else {
            return Self::default();
        };
        let cells = |k: usize| (((area[k + 2] - area[k]) / CELL).ceil() as usize).max(1);
        let size = [cells(0), cells(1)];
        let corner = [area[0], area[1]];
        let mut lists: Vec<Vec<(f32, usize)>> = vec![Vec::new(); size[0] * size[1]];
        for (i, l) in lights.iter().enumerate() {
            let a = l.area();
            let cell = |v: f32, k: usize| {
                (((v - corner[k]) / CELL).floor().max(0.0) as usize).min(size[k] - 1)
            };
            for row in cell(a[1], 1)..=cell(a[3], 1) {
                for column in cell(a[0], 0)..=cell(a[2], 0) {
                    let mid = |c: usize, k: usize| corner[k] + (c as f32 + 0.5) * CELL;
                    let w = l.weight([mid(column, 0), mid(row, 1)]);
                    lists[row * size[0] + column].push((w, i));
                }
            }
        }
        let mut data = vec![0.0; lists.len() * PARTS];
        for (cell, list) in lists.iter_mut().enumerate() {
            list.sort_by(|a, b| b.0.total_cmp(&a.0));
            list.truncate(PER_CELL);
            data[cell * PARTS] = (data.len() / PARTS) as f32;
            data[cell * PARTS + 1] = list.len() as f32;
            for (_, i) in list {
                data.extend(lights[*i].write());
            }
        }
        data.resize(data.len().next_multiple_of(WIDTH * PARTS), 0.0);
        Self { corner, size, data }
    }

    pub fn rows(&self) -> usize {
        self.data.len() / (WIDTH * PARTS)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn lamp(x: f32, z: f32) -> Light {
        Light {
            kind: Kind::Lamp,
            at: [x, 0.0, z],
            color: 0xff_80_40,
            face: [0.0, 0.0],
            strength: 1.0,
            half: 0.0,
            y: [4.6, 4.6],
            reach: 6.5,
        }
    }

    /// Lights in the cell of a place: their x.
    fn around(g: &Grid, p: [f32; 2]) -> Vec<f32> {
        let cell = |k: usize| ((p[k] - g.corner[k]) / CELL).floor() as usize;
        let c = (cell(1) * g.size[0] + cell(0)) * PARTS;
        let (from, count) = (g.data[c] as usize, g.data[c + 1] as usize);
        (0..count)
            .map(|i| g.data[(from + i * TEXELS) * PARTS])
            .collect()
    }

    #[test]
    fn every_place_in_reach_knows_the_lamp() {
        let lights = [lamp(3.0, 5.0), lamp(300.0, -90.0)];
        let g = Grid::of(&lights);
        for l in &lights {
            for step in 0..16 {
                let turn = step as f32 * 0.4;
                let p = [l.at[0] + 6.4 * turn.cos(), l.at[2] + 6.4 * turn.sin()];
                assert_eq!(around(&g, p), [l.at[0]]);
            }
        }
        assert_eq!(g.data.len(), g.rows() * WIDTH * PARTS);
    }

    #[test]
    fn a_crowded_cell_keeps_the_strongest() {
        let mut lights: Vec<Light> = (0..20).map(|i| lamp(i as f32 * 0.01, 0.0)).collect();
        lights[13].strength = 9.0;
        let near = around(&Grid::of(&lights), [0.0, 0.0]);
        assert_eq!(near.len(), PER_CELL);
        assert!((near[0] - 0.13).abs() < 1e-5);
    }

    #[test]
    fn a_long_sign_reaches_along_its_wall() {
        let mut sign = lamp(0.0, 0.0);
        (sign.kind, sign.face, sign.half) = (Kind::Tube, [0.0, 1.0], 10.0);
        let g = Grid::of(&[sign]);
        assert_eq!(around(&g, [15.0, 2.0]).len(), 1);
        assert!(g.size[0] > g.size[1]);
    }

    #[test]
    fn no_lights_no_grid() {
        assert_eq!(Grid::of(&[]).size, [0, 0]);
    }
}
