use super::erosion::{droplets, erode};
use super::grid::Field;
use super::kernels::{fbm, noise, plateau, slope, smooth, smooth_kernel};

const N: i32 = 64;

fn frame() -> Field {
    Field {
        cols: N,
        rows: N,
        ox: 0.0,
        oz: 0.0,
        cell: 8.0,
        lo: -8.0,
        hi: 300.0,
    }
}

fn flat(v: f32) -> Vec<f32> {
    vec![v; (N * N) as usize]
}

fn at(h: &[f32], ix: i32, iz: i32) -> f32 {
    h[(iz * N + ix) as usize]
}

/// Cone of height `top` around the grid center.
fn cone(top: f32) -> Vec<f32> {
    let f = frame();
    let mut h = flat(0.0);
    for iz in 0..N {
        for ix in 0..N {
            let (x, z) = f.center(ix, iz);
            let d = ((x - 256.0).powi(2) + (z - 256.0).powi(2)).sqrt();
            h[f.idx(ix, iz)] = (top * (1.0 - d / 160.0)).max(0.0);
        }
    }
    h
}

fn spike() -> Vec<f32> {
    let mut h = flat(0.0);
    h[(32 * N + 32) as usize] = 64.0;
    h
}

#[test]
fn smooth_kernel_grows_with_radius() {
    assert_eq!(smooth_kernel(8.0, 8.0), 1);
    assert!(smooth_kernel(80.0, 8.0) > smooth_kernel(24.0, 8.0));
    assert_eq!(smooth_kernel(5000.0, 8.0), 12);
}

#[test]
fn smooth_spreads_more_with_larger_radius() {
    let f = frame();
    let mut small = spike();
    let mut big = spike();
    smooth(&mut small, &f, &[], (260.0, 260.0), 16.0, 1.0);
    smooth(&mut big, &f, &[], (260.0, 260.0), 120.0, 1.0);
    assert!(at(&big, 32, 32) < at(&small, 32, 32));
    assert!(at(&big, 36, 32) > 0.0, "wide kernel reaches 4 cells away");
    assert_eq!(at(&small, 36, 32), 0.0);
}

#[test]
fn smooth_keeps_flat_and_locked() {
    let f = frame();
    let mut h = flat(5.0);
    smooth(&mut h, &f, &[], (260.0, 260.0), 80.0, 1.0);
    assert!(h.iter().all(|v| (v - 5.0).abs() < 1e-4));
    let mut s = spike();
    let mut lock = vec![0u8; (N * N) as usize];
    lock[(32 * N + 32) as usize] = 1;
    smooth(&mut s, &f, &lock, (260.0, 260.0), 80.0, 1.0);
    assert_eq!(at(&s, 32, 32), 64.0);
}

#[test]
fn slope_is_even_between_the_ends() {
    let f = frame();
    let mut h = flat(0.0);
    let b = slope(
        &mut h,
        &f,
        &[],
        (100.0, 260.0),
        (400.0, 260.0),
        0.0,
        30.0,
        40.0,
        1.0,
    );
    assert!(!b.is_empty());
    let (h1, h2, h3) = (at(&h, 20, 32), at(&h, 31, 32), at(&h, 42, 32));
    assert!(h1 < h2 && h2 < h3, "{h1} {h2} {h3}");
    assert!(((h2 - h1) - (h3 - h2)).abs() < 0.3, "even gradient");
    assert_eq!(at(&h, 31, 10), 0.0, "outside the band unchanged");
}

#[test]
fn plateau_only_lifts_up_to_target() {
    let f = frame();
    let base = cone(40.0);
    let mut h = base.clone();
    for _ in 0..40 {
        plateau(&mut h, &base, &f, &[], (130.0, 256.0), 120.0, 20.0, 0.5);
    }
    assert!(h.iter().zip(&base).all(|(a, b)| a >= b), "never lowers");
    assert!(h.iter().all(|&v| v <= 40.0));
    assert!((at(&h, 16, 32) - 20.0).abs() < 0.5, "core reaches target");
    assert_eq!(
        at(&h, 32, 32),
        at(&base, 32, 32),
        "summit above target stays"
    );
    let edge = at(&h, 3, 32);
    assert!(edge > at(&base, 3, 32) && edge < 20.0, "soft edge {edge}");
}

#[test]
fn noise_is_deterministic_and_does_not_stack() {
    let f = frame();
    let base = flat(10.0);
    let mut a = base.clone();
    let mut b = base.clone();
    noise(&mut a, &base, &f, &[], (256.0, 256.0), 100.0, 4.0, 7, 1.0);
    noise(&mut b, &base, &f, &[], (256.0, 256.0), 100.0, 4.0, 7, 1.0);
    assert_eq!(a, b);
    let once = a.clone();
    noise(&mut a, &base, &f, &[], (256.0, 256.0), 100.0, 4.0, 7, 1.0);
    assert_eq!(a, once, "second pass in the same stroke changes nothing");
    let spread = a.iter().map(|v| (v - 10.0).abs()).fold(0.0f32, f32::max);
    assert!(spread > 0.5 && spread <= 4.0, "{spread}");
    assert_ne!(fbm(100.0, 50.0, 1), fbm(100.0, 50.0, 2));
}

#[test]
fn erosion_stays_in_circle_and_bounds() {
    let f = frame();
    let base = cone(80.0);
    let mut h = base.clone();
    for s in 0..20 {
        erode(&mut h, &[], &f, &[], (256.0, 256.0), 80.0, 1.0, s);
    }
    assert!(h.iter().all(|v| v.is_finite() && *v >= -8.0 && *v <= 300.0));
    assert_eq!(at(&h, 2, 2), at(&base, 2, 2), "far outside unchanged");
    let changed = h
        .iter()
        .zip(&base)
        .filter(|(a, b)| (*a - *b).abs() > 0.01)
        .count();
    assert!(changed > 20, "{changed}");
    let mut again = base.clone();
    for s in 0..20 {
        erode(&mut again, &[], &f, &[], (256.0, 256.0), 80.0, 1.0, s);
    }
    assert_eq!(h, again, "deterministic per seed");
}

#[test]
fn erosion_flattens_a_cliff_and_respects_locks() {
    let f = frame();
    let mut h = flat(0.0);
    for iz in 0..N {
        for ix in 32..N {
            h[f.idx(ix, iz)] = 40.0;
        }
    }
    let step = |h: &[f32]| at(h, 32, 32) - at(h, 31, 32);
    let before = step(&h);
    let mut lock = vec![0u8; (N * N) as usize];
    lock[f.idx(32, 20)] = 1;
    for s in 0..30 {
        erode(&mut h, &[], &f, &lock, (256.0, 256.0), 100.0, 1.0, s);
    }
    assert!(step(&h) < before * 0.8, "cliff slumps: {}", step(&h));
    assert_eq!(at(&h, 32, 20), 40.0);
    assert!(droplets(200.0, 8.0, 1.0) > droplets(20.0, 8.0, 1.0));
}

/// Hillside rising 32 m over 100 m with gentle bumps (like a generated slope).
fn hillside() -> Vec<f32> {
    let f = frame();
    let mut h = flat(0.0);
    for iz in 0..N {
        for ix in 0..N {
            let (x, z) = f.center(ix, iz);
            let bumps = (x * 0.05).sin() * 1.5 + (z * 0.07).cos() * 1.2;
            h[f.idx(ix, iz)] = 42.0 + (x - 256.0) * 0.32 + bumps;
        }
    }
    h
}

/// Mean height and mean |4-neighbor Laplacian| of the cells within `r` of the center.
fn circle_stats(h: &[f32], r: f32) -> (f32, f32) {
    let f = frame();
    let (mut sum, mut lap, mut n) = (0.0, 0.0, 0.0);
    for iz in 1..N - 1 {
        for ix in 1..N - 1 {
            let (x, z) = f.center(ix, iz);
            if ((x - 256.0).powi(2) + (z - 256.0).powi(2)).sqrt() > r {
                continue;
            }
            let c = at(h, ix, iz);
            let around =
                at(h, ix + 1, iz) + at(h, ix - 1, iz) + at(h, ix, iz + 1) + at(h, ix, iz - 1);
            sum += c;
            lap += (around - 4.0 * c).abs();
            n += 1.0;
        }
    }
    (sum / n, lap / n)
}

/// Erosion held for `frames` stamps of one stroke (dose like 60 fps at strength 1).
fn hold_erosion(frames: u32) -> Vec<f32> {
    let f = frame();
    let base = hillside();
    let mut h = base.clone();
    for s in 0..frames {
        erode(
            &mut h,
            &base,
            &f,
            &[],
            (256.0, 256.0),
            50.0,
            20.0 / 60.0,
            7919 + s,
        );
    }
    h
}

#[test]
fn erosion_keeps_mass_and_stays_smooth() {
    let (mean0, rough0) = circle_stats(&hillside(), 50.0);
    let held = hold_erosion(180);
    let (mean, rough) = circle_stats(&held, 50.0);
    eprintln!("mean {mean0} -> {mean}, rough {rough0} -> {rough}");
    assert!((mean - mean0).abs() < 0.1, "mass kept: {mean0} -> {mean}");
    assert!(rough < rough0 + 0.5, "no jagged cells: {rough0} -> {rough}");
    let moved = held
        .iter()
        .zip(&hillside())
        .map(|(a, b)| (a - b).abs())
        .fold(0.0, f32::max);
    assert!(
        moved > 0.2 && moved <= super::erosion::MAX_CHANGE + 0.5,
        "visible but capped {moved}"
    );
}

#[test]
fn erosion_settles_when_held_longer() {
    let short = hold_erosion(180);
    let long = hold_erosion(360);
    let base = hillside();
    let change = |h: &[f32]| h.iter().zip(&base).map(|(a, b)| (a - b).abs()).sum::<f32>();
    let (first, second) = (change(&short), change(&long) - change(&short));
    eprintln!("first 3 s {first}, next 3 s {second}");
    assert!(second < first * 0.6, "effect fades: {first} then {second}");
}
