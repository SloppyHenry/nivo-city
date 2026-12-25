use super::shares::{Map, Spot};

/// 32 × 32 cells of 8 m of one soil, streets nowhere; even noise.
fn map(soil: u8) -> Map {
    Map {
        noise: vec![128; 16],
        noise_size: 4,
        soil: vec![soil; 1024],
        soil_size: [32, 32],
        near: vec![128; 256],
        near_size: [16, 16],
        rect: [0.0, 0.0, 256.0, 256.0],
    }
}

fn at(slope: f32, lawn: bool) -> Spot {
    Spot {
        x: 100.0,
        y: 5.0,
        z: 100.0,
        steep: 1.0 - 1.0 / (1.0 + slope * slope).sqrt(),
        lawn,
    }
}

#[test]
fn grass_follows_the_soil() {
    assert!(map(0).grass(&at(0.0, false)) > 0.99);
    assert!(map(1).grass(&at(0.0, false)) < 0.01, "field");
    assert!(map(1).grass(&at(0.0, true)) > 0.99, "planned lawn");
    let forest = map(2).grass(&at(0.0, false));
    assert!(forest > 0.1 && forest < 0.6, "forest {forest}");
    assert!(map(3).grass(&at(0.0, false)) < 0.2, "wasteland");
}

#[test]
fn grass_thins_out_softly_with_the_slope() {
    let m = map(0);
    let mut last = 1.0;
    let mut between = 0;
    for i in 0..=80 {
        let now = m.grass(&at(i as f32 * 0.025, false));
        assert!(now <= last + 1e-6, "rises at {i}");
        assert!(last - now < 0.15, "hard edge at slope {}", i as f32 * 0.025);
        between += i32::from(now > 0.15 && now < 0.95);
        last = now;
    }
    assert!(between >= 8, "wide transition, {between} steps");
    assert!(m.grass(&at(1.0, false)) > 0.05, "single tufts in the rock");
    assert!(m.grass(&at(2.0, false)) < 0.01, "none on a cliff");
}

#[test]
fn no_grass_on_a_street_side_as_dense_as_in_the_open() {
    let mut m = map(0);
    m.near = vec![0; 256];
    assert!(m.grass(&at(0.0, false)) < 0.7);
    m.near = vec![255; 256];
    assert!(m.grass(&at(0.0, false)) < 0.05, "sand at the water");
}

#[test]
fn shares_add_up() {
    for soil in 0..4 {
        for i in 0..12 {
            let q = map(soil).shares(&at(i as f32 * 0.15, false));
            let sum: f32 = q.ground.iter().sum::<f32>() + q.rock;
            assert!((sum - 1.0).abs() < 1e-4, "{sum}");
        }
    }
}

#[test]
fn without_a_map_everything_is_meadow() {
    assert!(Map::default().grass(&at(0.0, false)) > 0.99);
}
