//! Nearest point on the streets for many places at once (rule from `MapGeometry.nearest_street`).

use godot::prelude::*;

type P = [f32; 2];

/// Static interface for GDScript (`MapGeometry.nearest_streets`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct NearestStreetNative;

#[godot_api]
impl NearestStreetNative {
    /// `pieces`: start and end of every straight piece one after another. Per place of `at` the
    /// nearest point and the driving direction (length 1) there; empty without any piece.
    #[func]
    fn find(pieces: PackedVector2Array, at: PackedVector2Array) -> PackedVector2Array {
        let ends: Vec<P> = pieces.as_slice().iter().map(|v| [v.x, v.y]).collect();
        let mut out = PackedVector2Array::new();
        for p in at.as_slice() {
            let Some((pos, dir)) = nearest(&ends, [p.x, p.y]) else {
                return PackedVector2Array::new();
            };
            out.push(Vector2::new(pos[0], pos[1]));
            out.push(Vector2::new(dir[0], dir[1]));
        }
        out
    }
}

/// Point and direction on the nearest piece; the first one wins a tie, pieces without a length
/// do not count.
fn nearest(ends: &[P], p: P) -> Option<(P, P)> {
    let mut best = f32::INFINITY;
    let mut out = None;
    for e in ends.as_chunks::<2>().0 {
        let (a, n) = (e[0], [e[1][0] - e[0][0], e[1][1] - e[0][1]]);
        let len2 = n[0] * n[0] + n[1] * n[1];
        if len2 <= 0.0001 {
            continue;
        }
        let t = (((p[0] - a[0]) * n[0] + (p[1] - a[1]) * n[1]) / len2).clamp(0.0, 1.0);
        let q = [a[0] + n[0] * t, a[1] + n[1] * t];
        let d = (q[0] - p[0]).powi(2) + (q[1] - p[1]).powi(2);
        if d < best {
            best = d;
            let len = len2.sqrt();
            out = Some((q, [n[0] / len, n[1] / len]));
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn takes_the_nearest_piece_and_its_direction() {
        let ends = [[0.0, 0.0], [10.0, 0.0], [0.0, 5.0], [0.0, 25.0]];
        assert_eq!(nearest(&ends, [4.0, 1.0]), Some(([4.0, 0.0], [1.0, 0.0])));
        assert_eq!(
            nearest(&ends, [-2.0, 30.0]),
            Some(([0.0, 25.0], [0.0, 1.0]))
        );
    }

    #[test]
    fn first_wins_a_tie_and_points_do_not_count() {
        let ends = [
            [5.0, 0.0],
            [5.0, 0.0],
            [0.0, 1.0],
            [9.0, 1.0],
            [9.0, -1.0],
            [0.0, -1.0],
        ];
        assert_eq!(nearest(&ends, [5.0, 0.0]), Some(([5.0, 1.0], [1.0, 0.0])));
        assert_eq!(nearest(&[], [5.0, 0.0]), None);
    }
}
