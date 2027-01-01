//! What is lit on one car, as a row of numbers between game, simulation and texture.

/// Numbers per row.
pub const LEN: usize = 16;

pub const LEFT: u8 = 1;
pub const RIGHT: u8 = 2;
pub const BLUE: u8 = 4;

/// Strength of the tail lamps, plain and braking.
pub const TAIL: f32 = 0.35;
pub const BRAKE: f32 = 1.0;

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Row {
    /// Middle of the car on the road, and where its front points (x, z).
    pub at: [f32; 3],
    pub face: [f32; 2],
    /// Lamps: half spacing, distance ahead and behind, height (m).
    pub half: f32,
    pub front: f32,
    pub rear: f32,
    pub high: f32,
    /// Strength of headlamps and tail lamps.
    pub head: f32,
    pub tail: f32,
    /// [`LEFT`], [`RIGHT`], [`BLUE`].
    pub signs: u8,
    /// Linear color of the headlamps.
    pub color: [f32; 3],
}

impl Row {
    pub fn write(&self, out: &mut Vec<f32>) {
        let ([x, y, z], [fx, fz], [r, g, b]) = (self.at, self.face, self.color);
        let signs = f32::from(self.signs);
        #[rustfmt::skip]
        let row: [f32; LEN] = [
            x, y, z, fx, fz, self.half, self.front, self.rear, self.high, self.head, self.tail,
            signs, r, g, b, 0.0,
        ];
        out.extend_from_slice(&row);
    }

    fn of(v: &[f32; LEN]) -> Self {
        Self {
            at: [v[0], v[1], v[2]],
            face: [v[3], v[4]],
            half: v[5],
            front: v[6],
            rear: v[7],
            high: v[8],
            head: v[9],
            tail: v[10],
            signs: v[11] as u8,
            color: [v[12], v[13], v[14]],
        }
    }

    pub fn lit(&self) -> bool {
        self.head > 0.0 || self.tail > 0.0 || self.signs != 0
    }
}

pub fn read(rows: &[f32]) -> Vec<Row> {
    rows.as_chunks::<LEN>().0.iter().map(Row::of).collect()
}
