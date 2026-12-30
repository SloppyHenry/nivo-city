//! Driving tests: types differ, the body dives, leans, flies and tips, the sound glides.

use super::body::{Body, Controls};
use super::spec::{Motor, Spec};
use super::synth::{Drive, Synth};

const DT: f64 = 1.0 / 60.0;
const FLAT: [f64; 4] = [0.0; 4];

fn car(typ: &str) -> Body {
    let mut b = Body::new(Spec::of(typ).sized(4.5, 2.0, 2.7, 1.7));
    b.step(DT, Controls::default(), FLAT);
    b
}

fn gas() -> Controls {
    Controls {
        throttle: 1.0,
        ..Default::default()
    }
}

fn time_to(typ: &str, speed: f64) -> f64 {
    let mut b = car(typ);
    let mut t = 0.0;
    while b.u < speed && t < 60.0 {
        b.step(DT, gas(), FLAT);
        t += DT;
    }
    t
}

fn stop_distance(typ: &str, from: f64) -> f64 {
    let mut b = car(typ);
    b.u = from;
    let start = b.pos[1];
    let brake = Controls {
        brake: true,
        ..Default::default()
    };
    for _ in 0..600 {
        b.step(DT, brake, FLAT);
    }
    b.pos[1] - start
}

#[test]
fn a_sports_car_pulls_away_faster_than_a_van() {
    let (sport, van) = (
        time_to("car_roadster", 12.0),
        time_to("util_delivery_van", 12.0),
    );
    assert!(sport < 4.5, "roadster {sport}");
    assert!(van > sport * 1.3, "van {van} roadster {sport}");
}

#[test]
fn a_van_needs_longer_to_stop() {
    let (sport, van) = (
        stop_distance("car_roadster", 15.0),
        stop_distance("util_delivery_van", 15.0),
    );
    assert!(sport > 8.0 && sport < 16.0, "{sport}");
    assert!(van > sport * 1.3, "van {van} roadster {sport}");
}

#[test]
fn top_speed_is_the_type_s_and_coasting_stops_without_reversing() {
    let mut b = car("car_micro_city");
    for _ in 0..60 * 40 {
        b.step(DT, gas(), FLAT);
    }
    assert!((b.u - b.spec.top).abs() < 1.0, "{} vs {}", b.u, b.spec.top);
    for _ in 0..60 * 30 {
        b.step(DT, Controls::default(), FLAT);
    }
    assert!(b.u.abs() < 0.05, "{}", b.u);
}

#[test]
fn braking_dives_the_nose() {
    let mut b = car("car_hatchback");
    b.u = 15.0;
    let brake = Controls {
        brake: true,
        ..Default::default()
    };
    for _ in 0..20 {
        b.step(DT, brake, FLAT);
    }
    assert!(b.chassis.pitch > 0.02, "{}", b.chassis.pitch);
}

#[test]
fn a_curve_turns_and_leans_the_car_out() {
    let mut b = car("car_hatchback");
    b.u = 12.0;
    let turn = Controls {
        throttle: 0.3,
        steer: 1.0,
        ..Default::default()
    };
    let yaw = b.yaw;
    for _ in 0..40 {
        b.step(DT, turn, FLAT);
    }
    assert!(b.yaw < yaw - 0.3, "turns right: {}", b.yaw);
    assert!(
        b.chassis.roll < -0.02,
        "leans onto the left: {}",
        b.chassis.roll
    );
}

#[test]
fn too_fast_into_a_curve_slides() {
    let mut b = car("car_muscle_v8");
    b.u = 22.0;
    let turn = Controls {
        steer: 1.0,
        ..Default::default()
    };
    let mut skid: f64 = 0.0;
    for _ in 0..60 {
        b.step(DT, turn, FLAT);
        skid = skid.max(b.skid);
    }
    assert!(skid > 1.0, "{skid}");
}

/// A road that rises to a crest at z = 0 and falls away behind it.
fn crest(z: f64) -> f64 {
    if z < 0.0 { 0.0 } else { -0.08 * z * z }
}

fn over_crest(speed: f64) -> f64 {
    let mut b = car("car_hatchback");
    b.pos = [0.0, -10.0];
    b.u = speed;
    b.limit = speed;
    let mut air: f64 = 0.0;
    for _ in 0..120 {
        let (f, r) = (b.pos[1] + 1.35, b.pos[1] - 1.35);
        b.step(DT, gas(), [crest(f), crest(f), crest(r), crest(r)]);
        air = air.max(b.lift.air_time);
    }
    air
}

#[test]
fn fast_over_a_crest_takes_off_slow_does_not() {
    assert!(over_crest(4.0) < 0.05, "slow");
    assert!(over_crest(20.0) > 0.2, "fast");
}

#[test]
fn a_hard_side_hit_rolls_a_tall_van_over_and_it_comes_back() {
    let mut b = car("util_delivery_van");
    b.lift.kick(&b.spec.clone(), 25.0);
    let mut upset = false;
    for _ in 0..60 * 3 {
        b.step(DT, Controls::default(), FLAT);
        upset |= b.lift.upset();
    }
    assert!(upset, "tip {}", b.lift.tip);
    for _ in 0..60 * 5 {
        b.step(DT, Controls::default(), FLAT);
    }
    assert!(!b.lift.upset() && b.lift.tip.abs() < 0.01, "{}", b.lift.tip);
}

#[test]
fn a_light_side_hit_only_rocks() {
    let mut b = car("car_hatchback");
    b.lift.kick(&b.spec.clone(), 6.0);
    for _ in 0..120 {
        b.step(DT, Controls::default(), FLAT);
    }
    assert!(!b.lift.upset() && b.lift.tip.abs() < 1e-6);
}

fn biggest_jump(s: &mut Synth, d: Drive, frames: usize) -> (f32, f32) {
    s.set(d);
    let mut both = vec![[0.0f32; 2]; frames];
    s.fill(&mut both);
    let buf: Vec<f32> = both.iter().map(|v| v[0]).collect();
    let jump = buf
        .windows(2)
        .map(|w| (w[1] - w[0]).abs())
        .fold(0.0, f32::max);
    let loud = buf.iter().map(|v| v * v).sum::<f32>() / frames as f32;
    (jump, loud.sqrt())
}

#[test]
fn the_engine_glides_without_clicks() {
    let mut s = Synth::new(Motor::Petrol, 4, 44100.0);
    let idle = Drive::default();
    let (_, quiet) = biggest_jump(&mut s, idle, 4410);
    let full = Drive {
        speed: 18.0,
        throttle: 1.0,
        ..Default::default()
    };
    let (jump, loud) = biggest_jump(&mut s, full, 4410);
    assert!(loud > quiet * 1.3, "{quiet} {loud}");
    assert!(jump < 0.25, "click {jump}");
    let (jump, _) = biggest_jump(&mut s, idle, 4410);
    assert!(jump < 0.25, "click {jump}");
}

#[test]
fn an_electric_car_hums_quietly_and_whines_with_speed() {
    let mut s = Synth::new(Motor::Electric, 1, 44100.0);
    let stand = Drive::default();
    let (_, a) = biggest_jump(&mut s, stand, 8820);
    let fast = Drive {
        speed: 18.0,
        throttle: 1.0,
        ..Default::default()
    };
    let (_, b) = biggest_jump(&mut s, fast, 8820);
    assert!(a < 0.03, "{a}");
    assert!(b > a * 2.0, "{a} {b}");
}

#[test]
fn the_hum_rises_without_gears_and_stays_low() {
    for cylinders in [1, 4, 12] {
        let s = Synth::new(Motor::Electric, cylinders, 44100.0);
        let mut last = 0.0f32;
        for step in 0..=120 {
            let hz = s.hum_hz(step as f32 * 0.5);
            assert!(hz > last, "pitch dropped: {last} -> {hz}");
            last = hz;
        }
        assert!(last < 300.0, "{last} Hz at 60 m/s");
    }
}

/// Share of the power above `hz` in the sound of `d` after it has settled.
fn share_above(d: Drive, hz: f32) -> f32 {
    let rate = 32000.0;
    let mut s = Synth::new(Motor::Electric, 4, rate);
    s.set(d);
    let mut buf = vec![[0.0f32; 2]; 64000];
    s.fill(&mut buf);
    let a = 1.0 - (-std::f32::consts::TAU * hz / rate).exp();
    let (mut lows, mut all, mut high) = ([0.0f32; 4], 0.0, 0.0);
    for v in &buf[32000..] {
        let mut x = v[0];
        for l in &mut lows {
            *l += a * (x - *l);
            x -= *l;
        }
        all += v[0] * v[0];
        high += x * x;
    }
    high / all
}

#[test]
fn nothing_whistles_at_any_speed() {
    for speed in [5.0, 14.0, 28.0] {
        for (throttle, braking, skid) in [(1.0, false, 0.0), (0.2, false, 0.0), (0.0, true, 6.0)] {
            let part = share_above(
                Drive {
                    speed,
                    throttle,
                    braking,
                    skid,
                    ..Default::default()
                },
                2000.0,
            );
            assert!(
                part < 0.02,
                "{part} above 2 kHz at {speed} m/s, skid {skid}"
            );
        }
    }
}

#[test]
fn a_standing_car_is_silent_and_cruising_is_quieter_than_pulling() {
    let mut s = Synth::new(Motor::Electric, 4, 44100.0);
    let at = |speed, throttle| Drive {
        speed,
        throttle,
        ..Default::default()
    };
    let (_, stand) = biggest_jump(&mut s, at(0.0, 0.0), 44100);
    assert!(stand < 1e-4, "{stand}");
    biggest_jump(&mut s, at(8.0, 1.0), 44100);
    let (_, pull) = biggest_jump(&mut s, at(8.0, 1.0), 88200);
    biggest_jump(&mut s, at(8.0, 0.1), 44100);
    let (_, cruise) = biggest_jump(&mut s, at(8.0, 0.1), 88200);
    assert!(cruise < pull * 0.6, "{cruise} {pull}");
}

fn time_to_wet(typ: &str, speed: f64, wet: f64) -> (f64, f64) {
    let mut b = car(typ);
    b.wet = wet;
    let mut t = 0.0;
    let mut max_spin = 0.0f64;
    while b.u < speed && t < 60.0 {
        b.step(DT, gas(), FLAT);
        max_spin = max_spin.max(b.wheelspin);
        t += DT;
    }
    (t, max_spin)
}

#[test]
fn all_36_vehicles_are_electric_and_hit_dry_and_wet_targets() {
    const FIFTY_KMH: f64 = 50.0 / 3.6;
    let types = Spec::all_types();
    assert_eq!(types.len(), 36, "all 36 vehicle types present");
    for typ in &types {
        let s = Spec::of(typ);
        assert_eq!(s.motor, Motor::Electric, "{typ} must be electric");
        let target = if s.top >= FIFTY_KMH + 0.5 {
            FIFTY_KMH
        } else {
            s.top * 0.85
        };
        let (dry, _) = time_to_wet(typ, target, 0.0);
        let (wet, wet_spin) = time_to_wet(typ, target, 1.0);
        assert!(dry < 35.0, "{typ}: dry too slow ({dry:.2}s)");
        assert!(wet < 45.0, "{typ}: wet too slow ({wet:.2}s)");
        assert!(
            wet >= dry - 0.02,
            "{typ}: wet ({wet:.2}s) faster than dry ({dry:.2}s)"
        );
        assert!(
            wet_spin <= 0.2,
            "{typ}: wet traction control did not curb spin ({wet_spin:.2})"
        );
    }
    // 0..50 km/h targets: small ~3.5s, sedan ~2.5s, sports <2.0s.
    let small = time_to_wet("car_city_compact", FIFTY_KMH, 0.0).0;
    let sedan = time_to_wet("car_ev_sedan", FIFTY_KMH, 0.0).0;
    let sport = time_to_wet("car_neon_coupe", FIFTY_KMH, 0.0).0;
    let roadster = time_to_wet("car_roadster", FIFTY_KMH, 0.0).0;
    assert!(
        (2.8..=4.2).contains(&small),
        "small car 0-50 km/h = {small:.2}s (target ~3.5s)"
    );
    assert!(
        (2.0..=3.0).contains(&sedan),
        "sedan 0-50 km/h = {sedan:.2}s (target ~2.5s)"
    );
    assert!(
        sport < 2.0 && roadster < 2.0,
        "sports 0-50 km/h = coupe {sport:.2}s, roadster {roadster:.2}s (target <2.0s)"
    );
}

/// Writes the same ride (stand, 50, 100 km/h, braking, a slide) as WAV files to listen to.
#[test]
#[ignore]
fn export_rides_to_listen_to() {
    let Ok(dir) = std::env::var("NIVO_AUDIO_OUT_DIR") else {
        return;
    };
    let rate = 32000u32;
    // Time, speed, throttle, sideways slide; straight lines between them.
    let ride = [
        [0.0, 0.0, 0.0, 0.0],
        [2.5, 0.0, 0.0, 0.0],
        [2.8, 0.6, 0.75, 0.0],
        [8.0, 14.0, 0.75, 0.0],
        [8.4, 14.0, 0.18, 0.0],
        [14.0, 14.0, 0.18, 0.0],
        [14.3, 14.8, 0.9, 0.0],
        [19.0, 28.0, 0.9, 0.0],
        [19.4, 28.0, 0.25, 0.0],
        [23.4, 28.0, 0.25, 0.0],
        [23.6, 27.0, 0.0, 0.0],
        [30.0, 0.0, 0.0, 0.0],
        [32.0, 0.0, 0.0, 0.0],
        [36.0, 12.0, 1.0, 0.0],
        [36.4, 12.0, 0.3, 5.0],
        [37.6, 10.0, 0.3, 4.0],
        [38.0, 10.0, 0.2, 0.0],
        [40.0, 10.0, 0.2, 0.0f32],
    ];
    for typ in ["car_city_compact", "car_ev_sedan", "car_neon_coupe"] {
        let spec = car(typ).spec;
        let mut s = Synth::new(spec.motor, spec.cylinders, rate as f32);
        let mut buf = vec![[0.0f32; 2]; rate as usize / 100];
        let mut pcm: Vec<i16> = Vec::new();
        for step in 0..4000 {
            let t = step as f32 / 100.0;
            let n = ride.iter().rposition(|p| p[0] <= t).unwrap_or(0);
            let (a, b) = (ride[n], ride[(n + 1).min(ride.len() - 1)]);
            let u = (t - a[0]) / (b[0] - a[0]).max(1e-3);
            let at = |i: usize| a[i] + (b[i] - a[i]) * u;
            s.set(Drive {
                speed: at(1),
                throttle: at(2),
                braking: (23.5..30.0).contains(&t),
                skid: at(3),
                ..Default::default()
            });
            s.fill(&mut buf);
            pcm.extend(buf.iter().flatten().map(|v| (v * 32767.0) as i16));
        }
        write_wav(
            &std::path::Path::new(&dir).join(format!("{typ}.wav")),
            rate,
            &pcm,
        );
    }
}

fn write_wav(path: &std::path::Path, rate: u32, pcm: &[i16]) {
    let data_len = (pcm.len() * 2) as u32;
    let mut out = Vec::with_capacity(44 + data_len as usize);
    out.extend_from_slice(b"RIFF");
    out.extend_from_slice(&(36 + data_len).to_le_bytes());
    out.extend_from_slice(b"WAVEfmt ");
    out.extend_from_slice(&16u32.to_le_bytes());
    out.extend_from_slice(&1u16.to_le_bytes()); // PCM
    out.extend_from_slice(&2u16.to_le_bytes()); // stereo
    out.extend_from_slice(&rate.to_le_bytes());
    out.extend_from_slice(&(rate * 4).to_le_bytes());
    out.extend_from_slice(&4u16.to_le_bytes());
    out.extend_from_slice(&16u16.to_le_bytes());
    out.extend_from_slice(b"data");
    out.extend_from_slice(&data_len.to_le_bytes());
    for &sample in pcm {
        out.extend_from_slice(&sample.to_le_bytes());
    }
    std::fs::write(path, out).expect("write wav");
}

#[test]
fn a_standing_car_hit_from_the_side_slides_and_turns() {
    let mut b = Body::new(Spec::of("car_hatchback"));
    b.knock([4.0, 0.0], 1.0);
    for _ in 0..90 {
        b.step(DT, Controls::default(), FLAT);
    }
    assert!(b.pos[0] > 0.3, "slid {}", b.pos[0]);
    assert!(b.yaw.abs() > 0.1, "turned {}", b.yaw);
    for _ in 0..240 {
        b.step(DT, Controls::default(), FLAT);
    }
    assert!(b.velocity()[0].abs() < 0.1, "stops {:?}", b.velocity());
}

#[test]
fn a_post_stops_the_car_without_lifting_or_tipping_it() {
    let mut b = Body::new(Spec::default());
    b.place([0.0, 0.0], 0.0);
    b.u = 15.0;
    assert!((b.bump([0.0, -1.0], [0.0, 2.0]) - 15.0).abs() < 1e-9);
    assert!(b.u < 0.0 && b.u > -3.0, "{}", b.u);
    for _ in 0..60 {
        b.step(1.0 / 60.0, Controls::default(), [0.0; 4]);
        assert!(b.lift.y.abs() < 0.1 && b.lift.tip.abs() < 0.02);
    }
    assert_eq!(
        b.bump([0.0, 1.0], [0.0, -2.0]),
        0.0f64.max(-b.u),
        "only the speed into it"
    );
}

#[test]
fn hit_at_a_corner_the_car_turns_around_the_post() {
    let mut b = Body::new(Spec::default());
    b.u = 10.0;
    // Post at the front +x corner (left of the car): the nose swings to +x.
    b.bump([0.0, -1.0], [0.9, 2.0]);
    assert!(b.u > 0.5 && b.u < 9.0, "keeps part of the speed: {}", b.u);
    assert!(b.r < -0.3, "{}", b.r);
}

fn run_normal_course(typ: &str, wet: f64, snow: f64) -> (f64, f64, f64, f64, bool) {
    let mut b = car(typ);
    b.wet = wet;
    b.snow = snow;
    // Normal city driving speed so fast sports cars and city cars drive the same course.
    b.limit = b.spec.top.min(13.0);
    let mut max_skid = 0.0f64;
    let mut max_r = 0.0f64;
    let mut upset = false;
    let mut step_phase = |secs: f64, c: Controls| -> (f64, f64) {
        let n = (secs / DT).round() as usize;
        for _ in 0..n {
            b.step(DT, c, FLAT);
            max_skid = max_skid.max(b.skid);
            max_r = max_r.max(b.r.abs());
            upset |= b.lift.upset();
        }
        (b.v.abs(), b.r.abs())
    };
    // Phase 1: accelerate moderately straight
    step_phase(
        2.5,
        Controls {
            throttle: 0.65,
            ..Default::default()
        },
    );
    // Phase 2: gentle right curve
    step_phase(
        2.0,
        Controls {
            throttle: 0.45,
            steer: 0.35,
            ..Default::default()
        },
    );
    // Phase 3: straighten out
    let (settle_v, settle_r) = step_phase(
        1.5,
        Controls {
            throttle: 0.45,
            steer: 0.0,
            ..Default::default()
        },
    );
    // Phase 4: gentle left curve
    step_phase(
        2.0,
        Controls {
            throttle: 0.45,
            steer: -0.35,
            ..Default::default()
        },
    );
    // Phase 5: moderate brake
    step_phase(
        1.5,
        Controls {
            throttle: -0.5,
            steer: 0.0,
            ..Default::default()
        },
    );
    (max_skid, max_r, settle_v, settle_r, upset)
}

#[test]
fn all_drivable_cars_stay_on_course_dry_wet_and_snowy() {
    let conditions = [("dry", 0.0, 0.0), ("wet", 1.0, 0.0), ("snow", 0.0, 1.0)];
    for typ in Spec::all_types() {
        for &(label, wet, snow) in &conditions {
            let (max_skid, max_r, settle_v, settle_r, upset) = run_normal_course(&typ, wet, snow);
            assert!(!upset, "{typ} ({label}): tipped over during normal driving");
            assert!(
                max_skid < 2.2,
                "{typ} ({label}): excessive slide {max_skid:.2} m/s in normal driving"
            );
            assert!(
                max_r < 2.2,
                "{typ} ({label}): excessive yaw rate {max_r:.2} rad/s in normal driving"
            );
            assert!(
                settle_v < 0.6 && settle_r < 0.35,
                "{typ} ({label}): did not straighten cleanly (v={settle_v:.2}, r={settle_r:.2})"
            );
        }
    }
}

#[test]
fn hard_maneuver_slides_gently_and_countersteer_recovers() {
    let sample = [
        "car_jdm_coupe",
        "car_ev_sedan",
        "car_hatchback",
        "car_muscle_v8",
    ];
    for typ in sample {
        for &(label, wet, snow) in &[("wet", 1.0, 0.0), ("snow", 0.0, 1.0)] {
            let mut b = car(typ);
            b.wet = wet;
            b.snow = snow;
            b.u = 15.0;
            let mut peak_skid = 0.0f64;
            let mut peak_r = 0.0f64;
            // Full throttle + hard steering induces a gentle, controllable slide.
            for _ in 0..48 {
                b.step(
                    DT,
                    Controls {
                        throttle: 1.0,
                        steer: 1.0,
                        brake: false,
                    },
                    FLAT,
                );
                peak_skid = peak_skid.max(b.skid);
                peak_r = peak_r.max(b.r.abs());
            }
            assert!(
                peak_skid > 0.25 && peak_skid < 7.0,
                "{typ} ({label}): expected gentle slide, got {peak_skid:.2} m/s"
            );
            assert!(
                peak_r < 3.0,
                "{typ} ({label}): spun out under hard turn (r={peak_r:.2})"
            );
            // Countersteer and ease off throttle to catch the slide.
            for _ in 0..30 {
                b.step(
                    DT,
                    Controls {
                        throttle: 0.2,
                        steer: -0.4,
                        brake: false,
                    },
                    FLAT,
                );
            }
            for _ in 0..60 {
                b.step(
                    DT,
                    Controls {
                        throttle: 0.2,
                        steer: 0.0,
                        brake: false,
                    },
                    FLAT,
                );
            }
            assert!(
                b.v.abs() < 0.8 && b.r.abs() < 0.4,
                "{typ} ({label}): failed to recover after countersteer (v={:.2}, r={:.2})",
                b.v,
                b.r
            );

            // Hard braking while steering stays controllable without spinning out.
            let mut b2 = car(typ);
            b2.wet = wet;
            b2.snow = snow;
            b2.u = 16.0;
            let mut brake_r = 0.0f64;
            for _ in 0..60 {
                b2.step(
                    DT,
                    Controls {
                        throttle: 0.0,
                        steer: 0.8,
                        brake: true,
                    },
                    FLAT,
                );
                brake_r = brake_r.max(b2.r.abs());
            }
            assert!(
                brake_r < 2.5,
                "{typ} ({label}): spun under hard braking (r={brake_r:.2})"
            );
        }
    }
}
