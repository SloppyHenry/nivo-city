use super::bed::{Grid, P3};

const CLEAR: f64 = 0.06;
const FAR: f64 = 1.2;

/// Two triangles over the rectangle x0..x1, z0..z1 with height `y`.
fn quad(x0: f64, x1: f64, z0: f64, z1: f64, y: impl Fn(f64, f64) -> f64) -> Vec<[P3; 3]> {
    let p = |x: f64, z: f64| [x, y(x, z), z];
    vec![
        [p(x0, z0), p(x1, z0), p(x0, z1)],
        [p(x1, z0), p(x1, z1), p(x0, z1)],
    ]
}

fn heights(side: usize, step: f64, y: impl Fn(f64, f64) -> f64) -> Vec<f32> {
    (0..side * side)
        .map(|i| y((i % side) as f64 * step, (i / side) as f64 * step) as f32)
        .collect()
}

fn grid(h: &[f32], side: usize, corner: [f64; 2]) -> Grid<'_> {
    Grid {
        h,
        side,
        corner,
        step: 4.0,
    }
}

fn lowered(h: &[f32], drops: &[f32]) -> Vec<f32> {
    h.iter().zip(drops).map(|(a, b)| a - b).collect()
}

/// Bumpy hillside and a street with a crest across it: afterwards nothing stands out.
#[test]
fn terrain_stays_below_a_street_on_a_hillside() {
    let hill = |x: f64, z: f64| x * 0.12 + (z * 0.7).sin() * 0.5 + (x * 0.9).cos() * 0.3;
    let h = heights(17, 4.0, hill);
    let g = grid(&h, 17, [0.0, 0.0]);
    let mut road = Vec::new();
    for i in 0..30 {
        let z = 1.3 + f64::from(i) * 2.0;
        road.extend(quad(20.7, 31.2, z, z + 2.0, |x, z| {
            x * 0.12 - (z - 30.0).powi(2) * 0.0005
        }));
    }
    let before = g.above(&road, 0.0, FAR);
    assert!(before.above > 50.0 && before.worst[2] > 0.3, "{before:?}");
    assert!((before.checked - 10.5 * 60.0).abs() < 0.01, "{before:?}");
    let low = lowered(&h, &g.drops(&road, CLEAR, FAR));
    let after = grid(&low, 17, [0.0, 0.0]).above(&road, -CLEAR + 1e-4, FAR);
    assert!(after.above == 0.0, "{after:?}");
}

#[test]
fn points_away_from_the_street_stay() {
    let h = heights(9, 4.0, |_, _| 1.0);
    let road = quad(13.0, 14.0, 13.0, 14.0, |_, _| 0.9);
    let drops = grid(&h, 9, [0.0, 0.0]).drops(&road, CLEAR, FAR);
    let moved: Vec<usize> = (0..81).filter(|&i| drops[i] > 0.0).collect();
    assert_eq!(moved, [3 * 9 + 3, 3 * 9 + 4, 4 * 9 + 3]);
    assert!((drops[30] - 0.16).abs() < 1e-5);
}

/// A tunnel far below and a bridge above leave the terrain alone.
#[test]
fn tunnels_and_bridges_change_nothing() {
    let h = heights(9, 4.0, |_, _| 5.0);
    let mut road = quad(3.0, 20.0, 3.0, 9.0, |_, _| 0.0);
    road.extend(quad(3.0, 20.0, 12.0, 19.0, |_, _| 5.5));
    let g = grid(&h, 9, [0.0, 0.0]);
    assert!(g.drops(&road, CLEAR, FAR).iter().all(|&d| d == 0.0));
    assert_eq!(g.above(&road, 0.0, FAR).above, 0.0);
}

/// Neighboring tiles, each with one more row around it, lower their common points alike.
#[test]
fn neighboring_tiles_agree() {
    let hill = |x: f64, z: f64| (x * 0.31).sin() + (z * 0.47).cos();
    let road = quad(10.0, 60.0, 11.0, 23.0, |_, _| 0.2);
    let part = |from: usize| {
        let shift = from as f64 * 4.0;
        let h = heights(11, 4.0, |x, z| hill(x + shift, z));
        grid(&h, 11, [shift, 0.0]).drops(&road, CLEAR, FAR)
    };
    // Tile A has the points 1..=9, tile B 9..=17: both know point 9 with its surroundings.
    let (a, b) = (part(0), part(8));
    let mut moved = 0;
    for k in 1..10 {
        assert_eq!(a[k * 11 + 9], b[k * 11 + 1], "row {k}");
        moved += usize::from(a[k * 11 + 9] > 0.0);
    }
    assert!(moved > 2);
}
