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
    let mut buf = vec![0.0f32; frames];
    s.fill(&mut buf);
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
    let idle = Drive {
        top: 20.0,
        ..Default::default()
    };
    let (_, quiet) = biggest_jump(&mut s, idle, 4410);
    let full = Drive {
        speed: 18.0,
        top: 20.0,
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
    let stand = Drive {
        top: 20.0,
        ..Default::default()
    };
    let (_, a) = biggest_jump(&mut s, stand, 8820);
    let fast = Drive {
        speed: 18.0,
        top: 20.0,
        throttle: 1.0,
        ..Default::default()
    };
    let (_, b) = biggest_jump(&mut s, fast, 8820);
    assert!(a < 0.03, "{a}");
    assert!(b > a * 2.0, "{a} {b}");
}

#[test]
fn electric_sound_rises_smoothly_without_gear_shifts() {
    let mut s = Synth::new(Motor::Electric, 4, 44100.0);
    let top = 20.0;
    let mut prev = 0.0f32;
    for step in 0..=40 {
        let v = top * step as f32 / 40.0;
        s.set(Drive {
            speed: v,
            top,
            throttle: 1.0,
            ..Default::default()
        });
        let rpm = s.target_rpm();
        assert!(rpm >= prev, "pitch dropped at v={v}: {prev} -> {rpm}");
        prev = rpm;
    }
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

#[test]
#[ignore]
fn export_three_electric_audio_samples() {
    let Ok(dir) = std::env::var("NIVO_AUDIO_OUT_DIR") else {
        return;
    };
    let rate = 32000u32;
    let cases = [
        ("hoerprobe_kleinwagen.wav", "car_city_compact"),
        ("hoerprobe_limousine.wav", "car_ev_sedan"),
        ("hoerprobe_sportwagen.wav", "car_neon_coupe"),
    ];
    for (file, typ) in cases {
        let mut b = car(typ);
        let mut s = Synth::new(b.spec.motor, b.spec.cylinders, rate as f32);
        let mut pcm: Vec<i16> = Vec::new();
        let chunk = (rate as f64 * DT).round() as usize;
        let mut buf = vec![0.0f32; chunk];
        for step in 0..(60 * 8) {
            let t = step as f64 * DT;
            let ctrl = if t < 0.5 {
                Controls::default()
            } else if t < 4.5 {
                gas()
            } else if t < 6.0 {
                Controls::default()
            } else {
                Controls {
                    brake: true,
                    ..Default::default()
                }
            };
            b.step(DT, ctrl, FLAT);
            s.set(Drive {
                speed: b.u.abs() as f32,
                top: b.spec.top as f32,
                throttle: ctrl.throttle.max(0.0) as f32,
                braking: b.braking,
                skid: b.skid as f32,
                wheelspin: b.wheelspin as f32,
                airborne: !b.lift.contact(),
            });
            s.fill(&mut buf);
            for &v in &buf {
                pcm.push((v.clamp(-1.0, 1.0) * 32767.0) as i16);
            }
        }
        let path = std::path::Path::new(&dir).join(file);
        write_wav(&path, rate, &pcm);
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
    out.extend_from_slice(&1u16.to_le_bytes()); // mono
    out.extend_from_slice(&rate.to_le_bytes());
    out.extend_from_slice(&(rate * 2).to_le_bytes());
    out.extend_from_slice(&2u16.to_le_bytes());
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
