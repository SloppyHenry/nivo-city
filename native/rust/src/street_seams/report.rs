//! Worst value of one measure plus the number of findings above its limit.

#[derive(Clone, Debug)]
pub struct Worst {
    pub max: f64,
    pub x: f64,
    pub z: f64,
    /// Findings above `limit`.
    pub count: u32,
    pub limit: f64,
    /// Worst findings above the limit (value, x, z), at most [`TOP`], at least 2 m apart.
    pub top: Vec<(f64, f64, f64)>,
}

/// Number of worst places kept per measure.
pub const TOP: usize = 60;

impl Worst {
    pub fn new(limit: f64) -> Self {
        Self {
            max: 0.0,
            x: 0.0,
            z: 0.0,
            count: 0,
            limit,
            top: Vec::new(),
        }
    }

    pub fn add(&mut self, v: f64, x: f64, z: f64) {
        if v > self.limit {
            self.count += 1;
            self.keep(v, x, z);
        }
        if v > self.max {
            self.max = v;
            self.x = x;
            self.z = z;
        }
    }

    fn keep(&mut self, v: f64, x: f64, z: f64) {
        if let Some(k) = self
            .top
            .iter()
            .position(|t| (t.1 - x).powi(2) + (t.2 - z).powi(2) < 4.0)
        {
            if self.top[k].0 < v {
                self.top[k] = (v, x, z);
            }
        } else if self.top.len() < TOP {
            self.top.push((v, x, z));
        } else if let Some(k) = (0..TOP).min_by(|&a, &b| self.top[a].0.total_cmp(&self.top[b].0))
            && self.top[k].0 < v
        {
            self.top[k] = (v, x, z);
        }
    }
}
