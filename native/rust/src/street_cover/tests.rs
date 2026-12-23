use super::cover::{Cover, area};

/// A roadway 8 m wide along x at height `y`, with a sidewalk of 3 m on the far side.
fn street(y: f32) -> Cover {
    let mut c = Cover::default();
    for (layer, z0, z1) in [(0u8, -4.0, 4.0), (1u8, 4.0, 7.0)] {
        c.add(layer, [[0.0, z0], [100.0, z0], [100.0, z1]], [y; 3]);
        c.add(layer, [[0.0, z0], [0.0, z1], [100.0, z1]], [y; 3]);
    }
    c
}

fn square(x: f32, z: f32, half: f32) -> Vec<[f32; 2]> {
    vec![
        [x - half, z - half],
        [x + half, z - half],
        [x + half, z + half],
        [x - half, z + half],
    ]
}

#[test]
fn overlap_is_the_shared_area() {
    let c = street(0.0);
    assert!((c.overlap(0, &square(50.0, 0.0, 2.0), 0.0) - 16.0).abs() < 1e-2);
    // Half on the roadway, half on the sidewalk.
    assert!((c.overlap(0, &square(50.0, 4.0, 1.0), 0.0) - 2.0).abs() < 1e-2);
    assert!((c.overlap(1, &square(50.0, 4.0, 1.0), 0.0) - 2.0).abs() < 1e-2);
    assert_eq!(c.overlap(0, &square(50.0, 20.0, 5.0), 0.0), 0.0);
}

#[test]
fn concave_footprints_count_only_what_lies_on_the_street() {
    // A U around the roadway end: only the 2 m deep legs reach onto it.
    let u = vec![
        [10.0, 2.0],
        [12.0, 2.0],
        [12.0, 20.0],
        [18.0, 20.0],
        [18.0, 2.0],
        [20.0, 2.0],
        [20.0, 24.0],
        [10.0, 24.0],
    ];
    assert!(area(&u).abs() > 0.0);
    assert!((street(0.0).overlap(0, &u, 0.0) - 8.0).abs() < 1e-2);
}

#[test]
fn a_tunnel_below_does_not_block_a_bridge_above_does() {
    assert_eq!(street(-6.0).overlap(0, &square(50.0, 0.0, 2.0), 0.0), 0.0);
    assert!(street(6.0).overlap(0, &square(50.0, 0.0, 2.0), 0.0) > 15.0);
}

#[test]
fn height_and_touch() {
    let c = street(0.05);
    assert!((c.height(0, [50.0, 0.0], 0.0).unwrap() - 0.05).abs() < 1e-5);
    assert!(c.height(0, [50.0, 5.0], 0.0).is_none());
    assert!(c.touches(0, [50.0, 4.2], 0.3, 0.0));
    assert!(!c.touches(0, [50.0, 4.6], 0.3, 0.0));
}
