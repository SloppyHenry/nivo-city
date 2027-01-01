use super::*;

const DT: f32 = 1.0 / 60.0;
const SIZE: Size = Size {
    mass: 1500.0,
    width: 1.9,
    length: 4.1,
    base: 2.6,
    track: 1.6,
    cg: 0.5,
};

/// Quay at height `quay` up to z = 0, beyond it water at 0 over a bed at `bed`.
fn probes(p: &Plunge, quay: f32, bed: f32) -> [Probe; POINTS] {
    p.points().map(|q| {
        let land = q[2] < 0.0;
        Probe {
            road: if land { quay } else { f32::NAN },
            level: if land { f32::NAN } else { 0.0 },
            bed: if land { quay } else { bed },
            flow: [0.0; 2],
        }
    })
}

/// Front wheels just over the edge at `speed`.
fn over(quay: f32, speed: f32) -> Plunge {
    Plunge::new(
        SIZE,
        [0.0, quay, -1.2],
        [0.0; 3],
        [0.0, 0.0, speed],
        [0.0; 3],
    )
}

fn run(p: &mut Plunge, secs: f32, quay: f32, bed: f32, mut each: impl FnMut(&Plunge)) {
    for _ in 0..(secs / DT) as usize {
        let pr = probes(p, quay, bed);
        p.step(&pr, DT);
        each(p);
    }
}

#[test]
fn tips_over_the_edge_and_falls_freely() {
    let mut p = over(5.0, 8.0);
    let mut t = 0.0;
    let mut hit = 0.0f32;
    run(&mut p, 2.0, 5.0, -4.0, |p| {
        if p.wet_time == 0.0 {
            t += DT;
        }
        hit = hit.max(p.hit);
    });
    // Free fall from 5 m takes about 1 s and ends at about 10 m/s.
    assert!((0.8..1.5).contains(&t), "fell for {t} s");
    assert!(hit > 9.0, "hit with {hit} m/s");
    let mut slow = over(5.0, 2.0);
    let mut steep = 0.0f32;
    run(&mut slow, 1.2, 5.0, -4.0, |p| steep = steep.max(p.pitch));
    assert!(steep > 0.6, "slowly it goes over nose first: {steep}");
    let mut fast = over(5.0, 20.0);
    let mut flat = 0.0f32;
    run(&mut fast, 0.7, 5.0, -4.0, |p| flat = flat.max(p.pitch));
    assert!(flat < steep && flat > 0.05, "fast it flies flatter: {flat}");
}

#[test]
fn floats_first_then_sinks_nose_first_to_the_bed() {
    let mut p = over(3.0, 9.0);
    let (mut sunk_at, mut t) = (0.0, 0.0);
    let (mut float, mut nose) = (-9.0f32, 0.0f32);
    run(&mut p, 60.0, 3.0, -6.0, |p| {
        t += DT;
        if (t - 4.5).abs() < DT {
            float = p.origin()[1];
        }
        if p.phase == Phase::Sink {
            nose = nose.max(p.pitch);
            if sunk_at == 0.0 {
                sunk_at = t;
            }
        }
    });
    assert!((-0.9..-0.2).contains(&float), "floats at {float}");
    assert!((6.0..16.0).contains(&sunk_at), "sinks after {sunk_at} s");
    assert!(nose > 0.25, "nose first: {nose}");
    assert_eq!(p.phase, Phase::Rest, "{p:?}");
    assert!((p.origin()[1] + 6.0).abs() < 0.3, "bed: {}", p.origin()[1]);
    assert!(p.pitch.abs() < 0.15 && p.roll.abs() < 0.15, "{p:?}");
    assert!(!p.lit());
}

#[test]
fn stays_upright_and_finite_at_any_edge() {
    for quay in [0.4, 2.0, 8.0, 20.0] {
        for speed in [0.5, 3.0, 12.0, 30.0] {
            for yaw in [0.0, 0.6, 1.5, 3.1] {
                let (s, c) = f32::sin_cos(yaw);
                let vel = [s * speed, 0.0, c * speed];
                let mut p = Plunge::new(
                    SIZE,
                    [0.0, quay, -0.3],
                    [yaw, 0.0, 0.0],
                    vel,
                    [0.3, 0.0, 0.0],
                );
                run(&mut p, 45.0, quay, -5.0, |p| {
                    assert!(p.at.iter().all(|v| v.is_finite() && v.abs() < 2000.0));
                });
                // Nothing may be left hanging in the quay wall.
                if p.at[2] > 1.0 {
                    assert!(p.origin()[1] < -4.0, "{quay} {speed} {yaw}: {p:?}");
                }
            }
        }
    }
}

#[test]
fn lights_flicker_before_they_go_out() {
    let mut p = over(2.0, 8.0);
    let (mut changes, mut last) = (0, true);
    run(&mut p, 12.0, 2.0, -5.0, |p| {
        changes += i32::from(p.lit() != last);
        last = p.lit();
    });
    assert!(changes >= 5, "{changes}");
    assert!(!last);
}

#[test]
fn a_car_left_on_the_bed_stays_there() {
    let mut p = Plunge::sunk(SIZE, [0.0, -4.0, 20.0], 0.4);
    run(&mut p, 5.0, 2.0, -4.0, |_| ());
    assert!((p.origin()[1] + 4.0).abs() < 0.2, "{p:?}");
    assert_eq!(p.phase, Phase::Rest);
}

/// After the dive of the impact it comes up once and then lies calm: no hopping, also where the
/// nose meets the bed of a quay only a few metres deep.
#[test]
fn comes_up_once_and_then_lies_calm() {
    for speed in [3.0, 6.0, 13.0, 20.0] {
        let mut p = over(3.1, speed);
        let (mut high, mut low) = (-9.0f32, 9.0f32);
        run(&mut p, 7.0, 3.1, -2.5, |p| {
            let y = p.origin()[1];
            if p.wet_time > 0.8 {
                assert!(y < 0.4, "{speed} m/s: hops to {y}");
            }
            if (3.0..4.5).contains(&p.wet_time) {
                (high, low) = (high.max(y), low.min(y));
            }
        });
        assert!(high - low < 0.4, "{speed} m/s: bobs by {}", high - low);
    }
}
