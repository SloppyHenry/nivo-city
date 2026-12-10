//! Lane network like `LaneNet` (src/world/traffic/lanes/lane_net.gd): pieces with polyline,
//! arc lengths and successors. It is still built in GDScript; Rust receives the finished
//! pieces and computes position and heading on them.

/// Kind of piece (`LaneNet.Kind`).
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Kind {
    Lane,
    Link,
}

#[derive(Clone, Debug)]
pub struct Piece {
    pub kind: Kind,
    /// Support points (x, y, z).
    pub points: Vec<[f32; 3]>,
    /// Arc length per support point.
    pub cum: Vec<f32>,
    pub length: f32,
    /// Erlaubtes Tempo (m/s).
    pub speed: f64,
    pub next: Vec<i32>,
    pub light: i32,
    pub cw_in: i32,
    pub cw_out: i32,
    pub side: i32,
    pub src: i32,
}

impl Piece {
    /// Piece from points; arc lengths like `LaneNet.add_piece` (computed in f64, stored as f32).
    pub fn new(kind: Kind, points: Vec<[f32; 3]>, speed: f64) -> Self {
        let mut cum = vec![0f32];
        for j in 1..points.len() {
            let d = dist3(points[j], points[j - 1]);
            cum.push((cum[j - 1] as f64 + d as f64) as f32);
        }
        let length = *cum.last().unwrap();
        Self {
            kind,
            points,
            cum,
            length,
            speed,
            next: Vec::new(),
            light: -1,
            cw_in: -1,
            cw_out: -1,
            side: -1,
            src: -1,
        }
    }
}

/// Distance like Godot's `Vector3.distance_to` (f32).
fn dist3(a: [f32; 3], b: [f32; 3]) -> f32 {
    let (x, y, z) = (a[0] - b[0], a[1] - b[1], a[2] - b[2]);
    (x * x + y * y + z * z).sqrt()
}

#[derive(Default, Clone, Debug)]
pub struct LaneNet {
    pub pieces: Vec<Piece>,
}

impl LaneNet {
    /// Index of the segment for arc length `s` (`cum.bsearch(s) - 1`, clamped).
    fn segment(p: &Piece, s: f64) -> usize {
        let s32 = s as f32;
        // bsearch: first index with cum[i] >= s (Godot compares in f32).
        let idx = p.cum.partition_point(|&c| c < s32) as i64;
        (idx - 1).clamp(0, p.points.len() as i64 - 2) as usize
    }

    /// Point at arc length `s` on piece `i` (`LaneNet.point_at`).
    pub fn point_at(&self, i: usize, s: f64) -> [f32; 3] {
        let p = &self.pieces[i];
        let j = Self::segment(p, s);
        let seg = p.cum[j + 1] as f64 - p.cum[j] as f64;
        let t = if seg < 1e-6 {
            0.0
        } else {
            ((s - p.cum[j] as f64) / seg).clamp(0.0, 1.0)
        };
        lerp3(p.points[j], p.points[j + 1], t as f32)
    }

    /// Heading (xz, normalised) at arc length `s` (`LaneNet.heading_at`).
    pub fn heading_at(&self, i: usize, s: f64) -> [f32; 2] {
        let p = &self.pieces[i];
        Self::seg_dir(p, Self::segment(p, s))
    }

    /// Display heading (`LaneNet.smooth_heading_at`): blends between the directions of
    /// neighbouring segments (segment middle = own direction, corner = mean), so cars
    /// turn smoothly instead of in steps. Not used by the simulation.
    pub fn smooth_heading_at(&self, i: usize, s: f64) -> [f32; 2] {
        let p = &self.pieces[i];
        let j = Self::segment(p, s);
        let seg = p.cum[j + 1] as f64 - p.cum[j] as f64;
        let t = if seg < 1e-6 {
            0.5
        } else {
            ((s - p.cum[j] as f64) / seg).clamp(0.0, 1.0)
        } as f32;
        let n = p.points.len() - 1;
        let mut d = Self::seg_dir(p, j);
        let (k, w) = if t < 0.5 {
            (j.checked_sub(1), 0.5 - t)
        } else {
            (Some(j + 1).filter(|&k| k < n), t - 0.5)
        };
        if let Some(k) = k {
            let e = Self::seg_dir(p, k);
            d = [d[0] + (e[0] - d[0]) * w, d[1] + (e[1] - d[1]) * w];
        }
        let l2 = d[0] * d[0] + d[1] * d[1];
        if l2 > 1e-8 {
            let l = l2.sqrt();
            [d[0] / l, d[1] / l]
        } else {
            Self::seg_dir(p, j)
        }
    }

    /// Normalised xz direction of segment `j` ([0, 1] if degenerate).
    fn seg_dir(p: &Piece, j: usize) -> [f32; 2] {
        let (a, b) = (p.points[j], p.points[j + 1]);
        let v = [b[0] - a[0], b[2] - a[2]];
        let l2 = v[0] * v[0] + v[1] * v[1];
        if l2 > 1e-8 {
            let l = l2.sqrt();
            [v[0] / l, v[1] / l]
        } else {
            [0.0, 1.0]
        }
    }

    /// Indices of all lanes (without turn paths).
    pub fn lane_indices(&self) -> Vec<i32> {
        (0..self.pieces.len())
            .filter(|&i| self.pieces[i].kind == Kind::Lane)
            .map(|i| i as i32)
            .collect()
    }
}

/// `Vector3.lerp` in f32 (Godot: a + (b - a) * t).
fn lerp3(a: [f32; 3], b: [f32; 3], t: f32) -> [f32; 3] {
    [
        a[0] + (b[0] - a[0]) * t,
        a[1] + (b[1] - a[1]) * t,
        a[2] + (b[2] - a[2]) * t,
    ]
}

#[cfg(test)]
mod tests {
    use super::*;

    fn line() -> LaneNet {
        let p = Piece::new(
            Kind::Lane,
            vec![[0.0, 0.0, 0.0], [0.0, 0.0, 4.0], [3.0, 0.0, 8.0]],
            8.3,
        );
        LaneNet { pieces: vec![p] }
    }

    #[test]
    fn lengths_and_points() {
        let net = line();
        assert_eq!(net.pieces[0].length, 9.0);
        assert_eq!(net.point_at(0, 2.0), [0.0, 0.0, 2.0]);
        assert_eq!(net.point_at(0, 6.5), [1.5, 0.0, 6.0]);
        assert_eq!(net.point_at(0, 99.0), [3.0, 0.0, 8.0]);
        assert_eq!(net.heading_at(0, 1.0), [0.0, 1.0]);
        assert_eq!(net.heading_at(0, 5.0), [0.6, 0.8]);
        assert_eq!(net.smooth_heading_at(0, 6.5), [0.6, 0.8]);
        // Corner: mean of both segment directions.
        let h = net.smooth_heading_at(0, 4.0);
        assert!(
            (h[0] - 0.316).abs() < 0.01 && (h[1] - 0.949).abs() < 0.01,
            "{h:?}"
        );
    }
}
