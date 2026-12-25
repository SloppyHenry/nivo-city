//! The rule itself, line by line as in the shader.

/// Full grass where meadow leads the other soils by this much, none where it trails by as much:
/// about the range in which the height of the blocks decides in the shader.
const CONTEST: f32 = 0.35;
/// Steepness between which rock ends the grass. The rock itself comes within a third of this
/// range, which would be a line; so the tufts run out into it.
const ROCKY: [f32; 2] = [0.06, 0.42];
/// Chance of single tufts on bare rock and earth, and the steepness where they end too.
const SINGLE: f32 = 0.14;
const SINGLE_END: [f32; 2] = [0.34, 0.52];

/// A place on the drawn terrain; `steep` = 1 − normal.y.
pub struct Spot {
    pub x: f32,
    pub y: f32,
    pub z: f32,
    pub steep: f32,
    pub lawn: bool,
}

/// Meadow, earth, gravel, sand; rock; how wild the soil is by itself (for single tufts).
pub struct Shares {
    pub ground: [f32; 4],
    pub rock: f32,
    pub green: f32,
}

#[derive(Default)]
pub struct Map {
    pub noise: Vec<u8>,
    pub noise_size: usize,
    pub soil: Vec<u8>,
    pub soil_size: [usize; 2],
    pub near: Vec<u8>,
    pub near_size: [usize; 2],
    pub rect: [f32; 4],
}

pub fn smoothstep(a: f32, b: f32, x: f32) -> f32 {
    let t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// 1 up to the first value, 0 from the second on.
fn fade(range: [f32; 2], x: f32) -> f32 {
    1.0 - smoothstep(range[0], range[1], x)
}

fn mix(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

/// Four texels around `uv` with their weights; `at` turns a texel place into its value.
fn blend(uv: [f32; 2], size: [usize; 2], at: impl Fn(i64, i64) -> f32) -> f32 {
    let p = [uv[0] * size[0] as f32 - 0.5, uv[1] * size[1] as f32 - 0.5];
    let (x, y) = (p[0].floor(), p[1].floor());
    let (u, v) = (p[0] - x, p[1] - y);
    let (x, y) = (x as i64, y as i64);
    mix(
        mix(at(x, y), at(x + 1, y), u),
        mix(at(x, y + 1), at(x + 1, y + 1), u),
        v,
    )
}

fn clamped(size: [usize; 2], x: i64, y: i64) -> usize {
    let cx = x.clamp(0, size[0] as i64 - 1) as usize;
    let cy = y.clamp(0, size[1] as i64 - 1) as usize;
    cy * size[0] + cx
}

impl Map {
    fn has_map(&self) -> bool {
        let cells = self.soil_size[0] * self.soil_size[1];
        let coarse = self.near_size[0] * self.near_size[1];
        self.rect[2] > 0.0
            && cells > 0
            && coarse > 0
            && self.soil.len() >= cells
            && self.near.len() >= coarse
    }

    /// Repeating noise 0..1.
    fn noise_at(&self, uv: [f32; 2]) -> f32 {
        let n = self.noise_size;
        if n == 0 || self.noise.len() < n * n {
            return 0.0;
        }
        blend(uv, [n, n], |x, y| {
            let (x, y) = (x.rem_euclid(n as i64), y.rem_euclid(n as i64));
            f32::from(self.noise[y as usize * n + x as usize]) / 255.0
        })
    }

    /// Shares of field, forest and wasteland.
    fn soil_at(&self, x: f32, z: f32) -> [f32; 3] {
        let uv = [
            (x - self.rect[0]) / self.rect[2],
            (z - self.rect[1]) / self.rect[3],
        ];
        [1, 2, 3].map(|kind| {
            blend(uv, self.soil_size, |x, y| {
                f32::from(u8::from(self.soil[clamped(self.soil_size, x, y)] == kind))
            })
        })
    }

    fn near_at(&self, x: f32, z: f32) -> f32 {
        let uv = [
            (x - self.rect[0]) / self.rect[2],
            (z - self.rect[1]) / self.rect[3],
        ];
        blend(uv, self.near_size, |x, y| {
            f32::from(self.near[clamped(self.near_size, x, y)]) / 255.0
        })
    }

    pub fn shares(&self, s: &Spot) -> Shares {
        let broad = self.noise_at([s.x / 230.0, s.z / 230.0]);
        let spot = self.noise_at([s.z / 47.0, s.x / 47.0]);
        let mut soil = [0.0; 3];
        let mut near = 0.5;
        if self.has_map() && !s.lawn {
            soil = self.soil_at(s.x + (broad - 0.5) * 14.0, s.z + (spot - 0.5) * 14.0);
            near = self.near_at(s.x, s.z);
        }
        // smoothstep(0.42, 0.12, near) of the shader falls with nearness.
        let way = 1.0 - smoothstep(0.12, 0.42, near);
        let shore = smoothstep(0.55, 0.8, near + (spot - 0.5) * 0.12);
        let meadow = 1.0 - soil[0] - soil[1] - soil[2];
        let mut w = [
            meadow + soil[1] * 0.45 + soil[2] * 0.1,
            soil[0] * 0.95 + soil[1] * 0.55 + soil[2] * 0.3,
            soil[2] * 0.7,
            0.0,
        ];
        w[1] += smoothstep(0.62, 0.8, spot) * 0.5 + smoothstep(0.03, 0.12, s.steep) * 0.75;
        w[2] += smoothstep(35.0, 110.0, s.y + (broad - 0.5) * 40.0) * 0.9;
        let side = [w[0] * 0.55, 0.8, 0.25, 0.0];
        let bank = [0.0, 0.1, 0.45 + s.steep, 0.75 - s.steep];
        for i in 0..4 {
            w[i] = mix(mix(w[i], side[i], way * 0.8), bank[i], shore).max(0.0);
        }
        let mut rock = smoothstep(0.1, 0.24, s.steep + (spot - 0.5) * 0.1);
        rock *= 1.0 - way * 0.65;
        let sum = w.iter().sum::<f32>().max(0.001);
        Shares {
            ground: w.map(|v| v / sum * (1.0 - rock)),
            rock,
            green: (meadow + soil[1] * 0.9 + soil[2] * 0.6) * (1.0 - shore),
        }
    }

    pub fn grass(&self, s: &Spot) -> f32 {
        let q = self.shares(s);
        let open = (1.0 - q.rock).max(0.001);
        let [meadow, earth, gravel, sand] = q.ground.map(|v| v / open);
        let lead = meadow - earth.max(gravel).max(sand);
        let many = smoothstep(-CONTEST, CONTEST, lead) * fade(ROCKY, s.steep);
        many.max(SINGLE * q.green * fade(SINGLE_END, s.steep))
    }
}
