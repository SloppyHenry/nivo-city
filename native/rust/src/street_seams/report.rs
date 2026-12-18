//! Worst value of one measure plus the number of findings above its limit.

#[derive(Clone, Debug)]
pub struct Worst {
    pub max: f64,
    pub x: f64,
    pub z: f64,
    /// Findings above `limit`.
    pub count: u32,
    pub limit: f64,
}

impl Worst {
    pub fn new(limit: f64) -> Self {
        Self {
            max: 0.0,
            x: 0.0,
            z: 0.0,
            count: 0,
            limit,
        }
    }

    pub fn add(&mut self, v: f64, x: f64, z: f64) {
        if v > self.limit {
            self.count += 1;
        }
        if v > self.max {
            self.max = v;
            self.x = x;
            self.z = z;
        }
    }
}
