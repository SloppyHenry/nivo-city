//! The fine mesh in front of a wall: every 0.5 m along each wall line a point 0.3 m on the
//! water side must lie below the water level, whatever the grid cuts across the line.

use super::shape::{BASIN, QUAY, WALL, Work, carve, near};

const STEP: f32 = 2.0;
const N: usize = 90;
const START: (f32, f32) = (-60.0, -60.0);

/// Highest corner of the mesh cell holding (x, z): every triangle of it lies below that.
fn cell_top(hs: &[f32], x: f32, z: f32) -> f32 {
    let j = ((x - START.0) / STEP).floor() as usize;
    let k = ((z - START.1) / STEP).floor() as usize;
    let h = |a: usize, b: usize| hs[b * N + a];
    h(j, k)
        .max(h(j + 1, k))
        .max(h(j, k + 1))
        .max(h(j + 1, k + 1))
}

/// Samples along the closed or open edges of `w`, 0.3 m to the water side.
fn front_samples(w: &Work) -> Vec<(f32, f32)> {
    let closed = w.kind == BASIN;
    let n = w.pts.len();
    let segs = if closed { n } else { n - 1 };
    let mut out = Vec::new();
    for i in 0..segs {
        if closed && w.open[i] {
            continue;
        }
        let (a, b) = (w.pts[i], w.pts[(i + 1) % n]);
        let len = ((b.0 - a.0).powi(2) + (b.1 - a.1).powi(2)).sqrt();
        let d = ((b.0 - a.0) / len, (b.1 - a.1) / len);
        let left = (-d.1, d.0);
        let steps = (len / 0.5) as usize;
        for s in 1..steps {
            let t = s as f32 * 0.5;
            let p = (a.0 + d.0 * t, a.1 + d.1 * t);
            for sign in [1.0f32, -1.0] {
                let q = (p.0 + left.0 * 0.3 * sign, p.1 + left.1 * 0.3 * sign);
                let (sd, _, _) = near(&w.pts, closed, q.0, q.1);
                let water = if closed {
                    super::shape::inside(&w.pts, q.0, q.1)
                } else {
                    sd * w.side < 0.0
                };
                if water && sd.abs() > 0.29 && !(closed && near_open(w, q)) {
                    out.push(q);
                }
            }
        }
    }
    out
}

/// true within 3 m of an open basin edge (the mouth keeps the natural ground).
fn near_open(w: &Work, q: (f32, f32)) -> bool {
    let n = w.pts.len();
    (0..n).filter(|&i| w.open[i]).any(|i| {
        let seg = [w.pts[i], w.pts[(i + 1) % n]];
        near(&seg, false, q.0, q.1).0.abs() < 3.0
    })
}

fn assert_front_dry(w: Work) {
    let mut hs = vec![1.5; N * N];
    carve(std::slice::from_ref(&w), &mut hs, N, START, STEP);
    let samples = front_samples(&w);
    assert!(samples.len() > 50, "enough samples");
    for (x, z) in samples {
        let top = cell_top(&hs, x, z);
        assert!(top < w.level, "terrain {top} over the water at ({x}, {z})");
    }
}

#[test]
fn wall_with_a_kink_has_no_terrain_in_front() {
    // Odd angles so the grid cuts the line everywhere; 15° kink in the middle.
    let k = 15f32.to_radians();
    let (a, b): ((f32, f32), (f32, f32)) = ((-31.3, -37.1), (-3.7, -2.9));
    let dir: (f32, f32) = (b.0 - a.0, b.1 - a.1);
    let l = (dir.0 * dir.0 + dir.1 * dir.1).sqrt();
    let r = (
        dir.0 * k.cos() - dir.1 * k.sin(),
        dir.0 * k.sin() + dir.1 * k.cos(),
    );
    let c = (b.0 + r.0 / l * 30.0, b.1 + r.1 / l * 30.0);
    for side in [1.0, -1.0] {
        assert_front_dry(Work {
            kind: WALL,
            crest: 3.0,
            level: 0.0,
            depth: 2.5,
            side,
            pts: vec![a, b, c],
            open: vec![false; 3],
        });
    }
}

#[test]
fn quay_and_basin_have_no_terrain_in_front() {
    assert_front_dry(Work {
        kind: QUAY,
        crest: 2.5,
        level: -0.5,
        depth: 3.0,
        side: -1.0,
        pts: vec![(-40.3, 20.7), (35.1, -9.9)],
        open: vec![false; 2],
    });
    assert_front_dry(Work {
        kind: BASIN,
        crest: 2.0,
        level: -0.4,
        depth: 3.0,
        side: 1.0,
        pts: vec![(-20.5, -15.3), (21.1, -11.7), (18.9, 19.3), (-17.7, 22.9)],
        open: vec![false, false, false, true],
    });
}
