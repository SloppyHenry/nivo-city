//! Height of the rail top along a track: smooth, level at both ends, no overshoot. The
//! ground and water above push it down on their own.

/// Steepest grade.
pub const MAX_GRADE: f64 = 0.04;
/// The ground presses on a track only this far from its ends (m): the stations lie there.
const NEAR: f64 = 8.0;
/// How far a track may stick out before it is pushed down (m).
const OVER: f64 = 0.02;
/// Most rounds of pushing it down.
const ROUNDS: usize = 12;

/// Heights over distance: supports with their slopes, cubic in between.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Profile {
    s: Vec<f64>,
    y: Vec<f64>,
    m: Vec<f64>,
}

impl Profile {
    /// Through the `supports` (distance, height; rising distance).
    pub fn new(supports: &[(f64, f64)]) -> Self {
        Self::through(supports)
    }

    /// Through the `supports`, but below all `ceilings` (distance, height). An end that is
    /// `held` (a station) stays. Wherever the track sticks out, its worst place is pushed down.
    pub fn below(supports: &[(f64, f64)], ceilings: &[(f64, f64)], held: [bool; 2]) -> Self {
        let mut all = supports.to_vec();
        let [first, last] = held.map(usize::from);
        let end = all.len().saturating_sub(last).max(first);
        for q in &mut all[first..end] {
            let near = ceilings.iter().min_by(|a, b| {
                let far = |c: &(f64, f64)| (c.0 - q.0).abs();
                far(a).total_cmp(&far(b))
            });
            q.1 = near.map_or(q.1, |c| q.1.min(c.1));
        }
        let ends = [supports[0].0, supports[supports.len() - 1].0];
        let [a, b] = held.map(|h| if h { NEAR } else { -1.0 });
        let free = |s: f64| s > ends[0] + a && s < ends[1] - b;
        let open: Vec<_> = ceilings.iter().filter(|c| free(c.0)).collect();
        for _ in 0..ROUNDS {
            let p = Self::through(&all);
            let mut worst: Vec<(f64, f64, f64)> = Vec::new();
            let mut out = false;
            for c in &open {
                let over = p.at(c.0) - c.1;
                if over <= OVER {
                    out = false;
                    continue;
                }
                match worst.last_mut().filter(|_| out) {
                    Some(w) if w.2 >= over => {}
                    Some(w) => *w = (c.0, c.1, over),
                    None => worst.push((c.0, c.1, over)),
                }
                out = true;
            }
            if worst.is_empty() {
                return p;
            }
            for w in worst {
                match all.iter_mut().find(|q| (q.0 - w.0).abs() < 1.0) {
                    Some(q) => q.1 = q.1.min(w.1),
                    None => all.push((w.0, w.1)),
                }
            }
            all.sort_by(|a, b| a.0.total_cmp(&b.0));
        }
        Self::through(&all)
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
