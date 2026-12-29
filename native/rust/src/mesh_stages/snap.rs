//! Coarser copies of a mesh for the distance. The voxel models are built of thousands of small
//! steps, and simplifiers that only join edges get nowhere with them. Here every corner moves to
//! the nearest point of a grid finer than a pixel: steps narrower than the grid fold up and go,
//! the surface stays closed.

use std::collections::HashMap;

pub type V3 = [f32; 3];

/// Corners moved by the grid, as copies of the corners `from`, and the triangles between them.
#[derive(Default, Debug)]
pub struct Stage {
    pub from: Vec<i32>,
    pub points: Vec<V3>,
    pub index: Vec<i32>,
}

/// A triangle may turn by up to this much (cosine) when its corners move.
const TURN: f32 = 0.3;

fn sub(a: V3, b: V3) -> V3 {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}

fn cross(a: V3, b: V3) -> V3 {
    [
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    ]
}

fn dot(a: V3, b: V3) -> f32 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}

fn length(a: V3) -> f32 {
    dot(a, a).sqrt()
}

fn normal(p: [V3; 3]) -> V3 {
    cross(sub(p[1], p[0]), sub(p[2], p[0]))
}

/// The triangles `index` of `points` on a grid of `step`, starting at the lowest corner and
/// never beyond the highest, so the mesh does not grow. Corners marked in `fixed` (may be empty)
/// stay where they are.
pub fn snap(points: &[V3], index: &[i32], fixed: &[u8], step: f32) -> Stage {
    let mut low = [f32::INFINITY; 3];
    let mut high = [f32::NEG_INFINITY; 3];
    for p in points {
        for k in 0..3 {
            low[k] = low[k].min(p[k]);
            high[k] = high[k].max(p[k]);
        }
    }
    let cell = |i: usize| -> [i32; 3] {
        let p = points[i];
        std::array::from_fn(|k| ((p[k] - low[k]) / step).round() as i32)
    };
    let place = |i: usize| -> V3 {
        if fixed.get(i).is_some_and(|&f| f != 0) {
            return points[i];
        }
        let c = cell(i);
        std::array::from_fn(|k| (low[k] + c[k] as f32 * step).min(high[k]))
    };
    // Several triangles may fall onto the same three points: the one that was largest stays.
    let mut best: HashMap<[[i32; 3]; 3], (f32, usize)> = HashMap::new();
    let mut kept: Vec<usize> = Vec::new();
    for (t, tri) in index.as_chunks::<3>().0.iter().enumerate() {
        let corner: [usize; 3] = std::array::from_fn(|k| tri[k] as usize);
        let old = normal(corner.map(|i| points[i]));
        let new = normal(corner.map(place));
        let size = length(old);
        if length(new) < 1e-6 || dot(old, new) < TURN * size * length(new) {
            continue;
        }
        if corner
            .iter()
            .any(|&i| fixed.get(i).is_some_and(|&f| f != 0))
        {
            kept.push(t);
            continue;
        }
        let mut key = corner.map(cell);
        key.sort_unstable();
        let had = best.entry(key).or_insert((size, t));
        if size > had.0 {
            *had = (size, t);
        }
    }
    kept.extend(best.values().map(|b| b.1));
    kept.sort_unstable();
    let mut out = Stage::default();
    let mut number: HashMap<usize, i32> = HashMap::new();
    for t in kept {
        for &i in &index[t * 3..t * 3 + 3] {
            let i = i as usize;
            let n = *number.entry(i).or_insert_with(|| {
                out.from.push(i as i32);
                out.points.push(place(i));
                out.from.len() as i32 - 1
            });
            out.index.push(n);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Box from `a` to `b`, four own corners per side, facing outwards.
    fn cuboid(a: V3, b: V3, points: &mut Vec<V3>, index: &mut Vec<i32>) {
        for axis in 0..3 {
            let (u, v) = ((axis + 1) % 3, (axis + 2) % 3);
            for high in [false, true] {
                let first = points.len() as i32;
                for (s, t) in [(0, 0), (1, 0), (1, 1), (0, 1)] {
                    let mut p = [0.0; 3];
                    p[axis] = if high { b[axis] } else { a[axis] };
                    p[u] = if s == 0 { a[u] } else { b[u] };
                    p[v] = if t == 0 { a[v] } else { b[v] };
                    points.push(p);
                }
                let order = if high {
                    [0, 1, 2, 0, 2, 3]
                } else {
                    [0, 2, 1, 0, 3, 2]
                };
                index.extend(order.map(|i| first + i));
            }
        }
    }

    #[test]
    fn small_steps_go_and_the_house_stays() {
        let (mut p, mut i) = (Vec::new(), Vec::new());
        cuboid([0.0; 3], [8.0, 16.0, 8.0], &mut p, &mut i);
        for k in 0..20 {
            let y = 0.5 + k as f32 * 0.7;
            cuboid([1.0, y, 8.0], [7.0, y + 0.2, 8.2], &mut p, &mut i);
        }
        let s = snap(&p, &i, &[], 1.0);
        assert!(
            s.index.len() < i.len() / 4,
            "{} of {}",
            s.index.len(),
            i.len()
        );
        let top = s.points.iter().map(|q| q[1]).fold(0.0, f32::max);
        assert_eq!(top, 16.0);
        assert!(s.index.len() >= 36);
    }

    #[test]
    fn no_corner_moves_further_than_half_a_step() {
        let (mut p, mut i) = (Vec::new(), Vec::new());
        cuboid([0.3, 0.0, 0.1], [5.8, 7.7, 9.4], &mut p, &mut i);
        let s = snap(&p, &i, &[], 1.0);
        for (q, &from) in s.points.iter().zip(&s.from) {
            for k in 0..3 {
                assert!((q[k] - p[from as usize][k]).abs() <= 0.5001);
                assert!(q[k] <= [5.8, 7.7, 9.4][k]);
            }
        }
    }

    #[test]
    fn fixed_corners_keep_thin_lines() {
        let (mut p, mut i) = (Vec::new(), Vec::new());
        cuboid([0.0; 3], [0.1, 6.0, 0.1], &mut p, &mut i);
        assert!(snap(&p, &i, &[], 1.0).index.is_empty());
        let s = snap(&p, &i, &vec![1; p.len()], 1.0);
        assert_eq!(s.index.len(), i.len());
    }
}
