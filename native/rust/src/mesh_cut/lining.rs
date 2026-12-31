//! Walls around an opening in the ground: they close the open edge below the pavement, which
//! else shows what lies under it.

/// Corners and normals of a wall from each point of `rim` straight down to height `low`, seen
/// from the side of `middle`; four corners per piece (upper two first), pieces without height
/// are left out.
pub fn wall(rim: &[[f32; 3]], low: f32, middle: [f32; 3]) -> (Vec<[f32; 3]>, Vec<[f32; 3]>) {
    let (mut points, mut normals) = (Vec::new(), Vec::new());
    for [a, b] in rim.array_windows() {
        let d = [b[0] - a[0], b[2] - a[2]];
        let len = d[0].hypot(d[1]);
        if len < 1e-4 || a[1].max(b[1]) <= low {
            continue;
        }
        let mut n = [-d[1] / len, d[0] / len];
        let turned = n[0] * (middle[0] - a[0]) + n[1] * (middle[2] - a[2]) < 0.0;
        if turned {
            n = n.map(|v| -v);
        }
        let (a, b) = if turned { (b, a) } else { (a, b) };
        let foot = |p: &[f32; 3]| [p[0], low.min(p[1]), p[2]];
        points.extend([*a, *b, foot(b), foot(a)]);
        normals.extend([[n[0], 0.0, n[1]]; 4]);
    }
    (points, normals)
}

/// Two triangles per four corners, clockwise from the side of the normal (as the engine wants).
pub fn index(corners: usize) -> Vec<i32> {
    (0..corners as i32 / 4)
        .flat_map(|q| [0, 1, 2, 0, 2, 3].map(|i| q * 4 + i))
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    const RIM: [[f32; 3]; 4] = [
        [-1.0, 0.2, 3.0],
        [-1.0, 0.1, -3.0],
        [1.0, 0.0, -3.0],
        [1.0, 0.3, 3.0],
    ];

    #[test]
    fn walls_face_the_middle_whichever_way_the_rim_runs() {
        let mut back = RIM;
        back.reverse();
        for rim in [RIM, back] {
            let (p, n) = wall(&rim, -0.7, [0.0; 3]);
            assert_eq!(p.len(), 12);
            for t in index(p.len()).as_chunks::<3>().0 {
                let [a, b, c] = t.map(|i| p[i as usize]);
                let n = n[t[0] as usize];
                assert!(n[0] * -a[0] + n[2] * -a[2] > 0.0, "looks inwards");
                let (u, v): ([f32; 3], [f32; 3]) = (
                    std::array::from_fn(|k| b[k] - a[k]),
                    std::array::from_fn(|k| c[k] - a[k]),
                );
                let front = [u[2] * v[1] - u[1] * v[2], 0.0, u[1] * v[0] - u[0] * v[1]];
                assert!(front[0] * n[0] + front[2] * n[2] > 0.0, "clockwise");
            }
        }
    }

    #[test]
    fn nothing_where_the_pavement_lies_below_the_foot() {
        let low = [[-1.0, -0.8, 0.0], [1.0, -0.9, 0.0]];
        assert!(wall(&low, -0.7, [0.0, 0.0, 1.0]).0.is_empty());
    }
}
