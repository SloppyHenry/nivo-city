//! Outlines (simple polygons) and the distance between them.

#[derive(Clone, Debug)]
pub struct Outline {
    points: Vec<[f64; 2]>,
    /// x0, z0, x1, z1
    bounds: [f64; 4],
}

impl Outline {
    pub fn new(points: Vec<[f64; 2]>) -> Self {
        let mut b = [f64::MAX, f64::MAX, f64::MIN, f64::MIN];
        for p in &points {
            b = [
                b[0].min(p[0]),
                b[1].min(p[1]),
                b[2].max(p[0]),
                b[3].max(p[1]),
            ];
        }
        Self { points, bounds: b }
    }

    pub fn middle(&self) -> [f64; 2] {
        let b = self.bounds;
        [0.5 * (b[0] + b[2]), 0.5 * (b[1] + b[3])]
    }

    pub fn boxes_meet(&self, o: &Self, more: f64) -> bool {
        let (a, b) = (self.bounds, o.bounds);
        a[0] < b[2] + more && b[0] < a[2] + more && a[1] < b[3] + more && b[1] < a[3] + more
    }

    /// Whether the two touch, cross or one lies in the other.
    pub fn meets(&self, o: &Self) -> bool {
        self.boxes_meet(o, 0.0) && gap(self, o) <= 0.0
    }

    fn edges(&self) -> impl Iterator<Item = ([f64; 2], [f64; 2])> + '_ {
        let n = self.points.len();
        (0..n).map(move |i| (self.points[i], self.points[(i + 1) % n]))
    }

    pub fn contains(&self, p: [f64; 2]) -> bool {
        self.edges().fold(false, |inside, (a, b)| {
            let crosses = (a[1] > p[1]) != (b[1] > p[1])
                && p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0];
            inside != crosses
        })
    }
}

/// Distance between two outlines; 0 if they touch, cross or one lies in the other.
pub fn gap(a: &Outline, b: &Outline) -> f64 {
    if a.points.first().is_some_and(|p| b.contains(*p))
        || b.points.first().is_some_and(|p| a.contains(*p))
    {
        return 0.0;
    }
    let mut best = f64::MAX;
    for (p, q) in a.edges() {
        for (r, s) in b.edges() {
            if cross(p, q, r, s) {
                return 0.0;
            }
            for (o, u, v) in [(p, r, s), (q, r, s), (r, p, q), (s, p, q)] {
                best = best.min(from_edge(o, u, v));
            }
        }
    }
    best
}

fn side(a: [f64; 2], b: [f64; 2], p: [f64; 2]) -> f64 {
    (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])
}

fn cross(p: [f64; 2], q: [f64; 2], r: [f64; 2], s: [f64; 2]) -> bool {
    side(p, q, r) * side(p, q, s) < 0.0 && side(r, s, p) * side(r, s, q) < 0.0
}

fn from_edge(p: [f64; 2], a: [f64; 2], b: [f64; 2]) -> f64 {
    let (dx, dz) = (b[0] - a[0], b[1] - a[1]);
    let l2 = (dx * dx + dz * dz).max(1e-12);
    let t = (((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l2).clamp(0.0, 1.0);
    (a[0] + dx * t - p[0]).hypot(a[1] + dz * t - p[1])
}
