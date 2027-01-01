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
    assert!((-1.3..-0.7).contains(&float), "floats at {float}");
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

const BUS: Size = Size {
    mass: 11_000.0,
    width: 2.5,
    length: 11.5,
    base: 5.9,
    track: 2.1,
    cg: 0.9,
};

/// Heavy: from any height and at any speed it dives in, comes up once, never higher than an
/// empty car floats, and from then on only lies deeper.
#[test]
fn dives_in_and_never_bounces() {
    for size in [SIZE, BUS] {
        for quay in [1.0, 3.1, 8.0, 20.0] {
            for speed in [3.0, 9.0, 20.0, 35.0] {
                let mut p = over(quay, speed);
                p = Plunge::new(size, p.origin(), [0.0; 3], p.vel, [0.0; 3]);
                // Origin of an empty car afloat: sill and the share of its hull under water.
                let calm = -(SILL + HULL / (1.0 + SPARE * p.light()));
                let (mut low, mut turned, mut top) = (9.0f32, false, -99.0f32);
                let mut dive = 9.0f32;
                let (mut second, mut mean) = (0.0f32, Vec::new());
                let mut n = 0;
                run(&mut p, 20.0, quay, -40.0, |p| {
                    // Not while a long one still hangs over the edge.
                    let y = p.at[1] - p.size.cg;
                    if p.wet_time < 2.0 {
                        dive = dive.min(y);
                    }
                    if p.wet_time < 0.3 || p.points().iter().any(|q| q[2] < 0.0) {
                        return;
                    }
                    low = low.min(y);
                    turned |= y > low + 0.02;
                    if turned {
                        top = top.max(y);
                    }
                    if p.wet_time > 6.0 / p.light() {
                        second += y / 60.0;
                        n += 1;
                        if n % 60 == 0 {
                            mean.push(second);
                            second = 0.0;
                        }
                    }
                });
                let what = format!("{} kg, {quay} m, {speed} m/s", size.mass);
                assert!(top < calm + 0.15, "{what}: comes up to {top}, calm {calm}");
                assert!(
                    quay < 3.0 || dive < calm - 0.25,
                    "{what}: dives to {dive} only"
                );
                assert!(
                    size.mass > 2000.0 || top > calm - 0.6,
                    "{what}: comes up to {top} only"
                );
                for w in mean.windows(2) {
                    assert!(w[1] < w[0] + 0.02, "{what}: rises again {mean:?}");
                }
            }
        }
    }
}

/// Water to the windows within seconds, leaning to one side, and still time to get out.
#[test]
fn fills_at_once_and_goes_under_slowly() {
    let mut p = over(3.1, 9.0);
    let (mut deep_at, mut under_at, mut lean, mut last) = (0.0f32, 0.0f32, 0.0f32, 0.0f32);
    let mut fastest = 0.0f32;
    run(&mut p, 25.0, 3.1, -40.0, |p| {
        assert!(p.filled() >= last, "only ever fuller");
        last = p.filled();
        let t = p.wet_time;
        if t > 2.5 && deep_at == 0.0 && p.at[1] - p.size.cg < -0.85 {
            deep_at = t;
        }
        if p.phase == Phase::Sink && p.roof_under(0.0) > 0.25 && under_at == 0.0 {
            under_at = t;
        }
        if t > 3.0 {
            lean = lean.max(p.roll.abs());
            fastest = fastest.max(-p.vel[1]);
        }
    });
    assert!(deep_at > 0.0 && deep_at < 4.0, "low after {deep_at} s");
    assert!((5.5..13.0).contains(&under_at), "under after {under_at} s");
    assert!((0.04..0.6).contains(&lean), "leans by {lean}");
    assert!(fastest < 1.0, "sinks at {fastest} m/s");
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
                assert!(y < -0.3, "{speed} m/s: hops to {y}");
            }
            if (3.0..4.5).contains(&p.wet_time) {
                (high, low) = (high.max(y), low.min(y));
            }
        });
        assert!(high - low < 0.4, "{speed} m/s: bobs by {}", high - low);
    }
}

/// Steps a car in a river with `flow` over a bed at `bed` for `secs`.
fn river(p: &mut Plunge, flow: [f32; 2], bed: f32, secs: f32, mut each: impl FnMut(&Plunge)) {
    for _ in 0..(secs / DT) as usize {
        let mut pr = probes(p, 3.0, bed);
        for q in &mut pr {
            q.flow = flow;
        }
        p.step(&pr, DT);
        each(p);
    }
}

/// A full car hardly weighs on the bed: the current of a river must not push it along or tip it
/// over, from whichever side it comes, nor against the quay.
#[test]
fn lies_still_in_a_river() {
    for flow in [
        [0.8, 0.0],
        [-0.8, 0.0],
        [0.0, 0.8],
        [0.0, -0.8],
        [0.6, -0.6],
    ] {
        let mut p = over(3.0, 9.0);
        let mut lies: Option<[f32; 3]> = None;
        river(&mut p, flow, -4.0, 60.0, |p| {
            if p.phase == Phase::Rest {
                // Never while it floats or goes down.
                assert!(p.filled() >= 1.0 && p.origin()[1] < -3.8, "{flow:?}: {p:?}");
                assert_eq!(*lies.get_or_insert(p.at), p.at, "{flow:?} moved");
            } else {
                assert!(lies.is_none(), "{flow:?} woke up: {p:?}");
            }
        });
        assert!(lies.is_some(), "{flow:?}: {p:?}");
        assert!(p.roll.abs() < 0.2, "{flow:?} on its wheels: {p:?}");
    }
}

#[test]
fn wakes_when_pushed_or_when_the_ground_changes() {
    let mut p = over(3.0, 9.0);
    let calm = [0.0; 2];
    river(&mut p, calm, -4.0, 40.0, |_| ());
    assert_eq!(p.phase, Phase::Rest);
    p.nudge([0.01, 0.0, 0.0], 0.0);
    river(&mut p, calm, -4.0, DT * 1.5, |_| ());
    assert_eq!(p.phase, Phase::Rest, "a touch is no push");
    p.nudge([0.0, 0.5, 0.5], 0.0);
    river(&mut p, calm, -4.0, DT * 1.5, |_| ());
    assert_eq!(p.phase, Phase::Sink, "pushed");
    river(&mut p, calm, -4.0, 10.0, |_| ());
    assert_eq!(p.phase, Phase::Rest);
    assert!((p.origin()[1] + 4.0).abs() < 0.2, "down again: {p:?}");
    river(&mut p, calm, -6.0, 15.0, |_| ());
    assert_eq!(p.phase, Phase::Rest);
    assert!((p.origin()[1] + 6.0).abs() < 0.2, "follows the bed: {p:?}");
    p.wake();
    assert_eq!(p.phase, Phase::Sink, "someone got in");
}
