//! Height of the rail top along a track: smooth, level at both ends, no overshoot. Water
//! and other obstacles push it down on their own.

/// Steepest grade.
pub const MAX_GRADE: f64 = 0.04;

/// Stretch of the track where the rail top must not be higher than `top`.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Under {
    pub from: f64,
    pub to: f64,
    pub top: f64,
}

/// Heights over distance: supports with their slopes, cubic in between.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Profile {
    s: Vec<f64>,
    y: Vec<f64>,
    m: Vec<f64>,
}

impl Profile {
    /// Through the `supports` (distance, height; rising distance), below all of `under`.
    pub fn new(supports: &[(f64, f64)], under: &[Under]) -> Self {
        let mut all = supports.to_vec();
        let mut p = Self::through(&all);
        for u in under {
            if p.highest(u.from, u.to) <= u.top + 1e-6 {
                continue;
            }
            all.retain(|q| q.0 < u.from - 1.0 || q.0 > u.to + 1.0);
            all.push((u.from, u.top));
            all.push((u.to, u.top));
            all.sort_by(|a, b| a.0.total_cmp(&b.0));
            p = Self::through(&all);
        }
        p
    }

    fn through(q: &[(f64, f64)]) -> Self {
        let n = q.len();
        let mut m = vec![0.0; n];
        let slope = |i: usize| (q[i + 1].1 - q[i].1) / (q[i + 1].0 - q[i].0).max(0.01);
        for (i, m) in m.iter_mut().enumerate().take(n.saturating_sub(1)).skip(1) {
            let (a, b) = (slope(i - 1), slope(i));
            // Harmonic mean: level at every high and low point, never overshoots.
            if a * b > 0.0 {
                *m = 2.0 * a * b / (a + b);
            }
        }
        Self {
            s: q.iter().map(|v| v.0).collect(),
            y: q.iter().map(|v| v.1).collect(),
            m,
        }
    }

    /// Distance and height of every support.
    pub fn supports(&self) -> Vec<(f64, f64)> {
        self.s.iter().copied().zip(self.y.iter().copied()).collect()
    }

    pub fn at(&self, s: f64) -> f64 {
        let n = self.s.len();
        if n == 0 {
            return 0.0;
        }
        if s <= self.s[0] {
            return self.y[0];
        }
        if s >= self.s[n - 1] {
            return self.y[n - 1];
        }
        let i = self.s.partition_point(|v| *v <= s) - 1;
        let w = self.s[i + 1] - self.s[i];
        let t = (s - self.s[i]) / w;
        let (t2, t3) = (t * t, t * t * t);
        self.y[i] * (2.0 * t3 - 3.0 * t2 + 1.0)
            + self.m[i] * w * (t3 - 2.0 * t2 + t)
            + self.y[i + 1] * (3.0 * t2 - 2.0 * t3)
            + self.m[i + 1] * w * (t3 - t2)
    }

    fn highest(&self, from: f64, to: f64) -> f64 {
        (0..=16).fold(f64::MIN, |m, i| {
            m.max(self.at(from + (to - from) * f64::from(i) / 16.0))
        })
    }

    /// Steepest grade anywhere (exact: ends and turning point of every cubic).
    pub fn steepest(&self) -> f64 {
        let mut out: f64 = 0.0;
        for i in 0..self.s.len().saturating_sub(1) {
            let w = (self.s[i + 1] - self.s[i]).max(0.01);
            let d = (self.y[i + 1] - self.y[i]) / w;
            let (a, b) = (self.m[i], self.m[i + 1]);
            out = out.max(a.abs()).max(b.abs());
            // Grade g(t) = a + 2 t (3d - 2a - b) + 3 t^2 (a + b - 2d)
            let (p, q) = (3.0 * d - 2.0 * a - b, a + b - 2.0 * d);
            if q.abs() > 1e-12 {
                let t = -p / (3.0 * q);
                if (0.0..=1.0).contains(&t) {
                    out = out.max((a + 2.0 * t * p + 3.0 * t * t * q).abs());
                }
            }
        }
        out
    }
}
