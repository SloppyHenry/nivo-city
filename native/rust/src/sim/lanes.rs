//! Spurnetz wie `LaneNet` (src/world/traffic/lanes/lane_net.gd): Stücke mit Polylinie,
//! Bogenlängen und Nachfolgern. Gebaut wird weiter in GDScript; Rust bekommt die fertigen
//! Stücke und rechnet Lage und Richtung darauf.

/// Art eines Stücks (`LaneNet.Kind`).
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Kind {
    Lane,
    Link,
}

#[derive(Clone, Debug)]
pub struct Piece {
    pub kind: Kind,
    /// Stützpunkte (x, y, z).
    pub points: Vec<[f32; 3]>,
    /// Bogenlänge je Stützpunkt.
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
    /// Stück aus Punkten; Bogenlängen wie `LaneNet.add_piece` (f64 gerechnet, f32 gespeichert).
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

/// Abstand wie Godots `Vector3.distance_to` (f32).
fn dist3(a: [f32; 3], b: [f32; 3]) -> f32 {
    let (x, y, z) = (a[0] - b[0], a[1] - b[1], a[2] - b[2]);
    (x * x + y * y + z * z).sqrt()
}

#[derive(Default, Clone, Debug)]
pub struct LaneNet {
    pub pieces: Vec<Piece>,
}

impl LaneNet {
    /// Index des Segments für Bogenlänge `s` (`cum.bsearch(s) - 1`, begrenzt).
    fn segment(p: &Piece, s: f64) -> usize {
        let s32 = s as f32;
        // bsearch: erster Index mit cum[i] >= s (Godot vergleicht in f32).
        let idx = p.cum.partition_point(|&c| c < s32) as i64;
        (idx - 1).clamp(0, p.points.len() as i64 - 2) as usize
    }

    /// Punkt bei Bogenlänge `s` auf Stück `i` (`LaneNet.point_at`).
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

    /// Fahrtrichtung (xz, normiert) bei Bogenlänge `s` (`LaneNet.heading_at`).
    pub fn heading_at(&self, i: usize, s: f64) -> [f32; 2] {
        let p = &self.pieces[i];
        let j = Self::segment(p, s);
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

    /// Indizes aller Spuren (ohne Abbiegewege).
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
    }
}
