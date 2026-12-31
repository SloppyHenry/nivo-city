use super::*;

const DT: f32 = 1.0 / 60.0;

fn run(mut s: Swim, level: f32, bed: f32, down: bool, up: bool, secs: f32) -> Swim {
    for _ in 0..(secs / DT) as usize {
        s = step(s, level, bed, down, up, DT);
    }
    s
}

#[test]
fn shallow_water_is_waded_and_slows_down() {
    let s = step(Swim { y: 0.0, mode: DRY }, 0.0, -0.8, false, false, DT);
    assert_eq!(
        s,
        Swim {
            y: -0.8,
            mode: WADE
        }
    );
    assert!(speed(WADE, 0.8, 1.8, false) < 1.8 && speed(WADE, 0.8, 1.8, false) > 0.7);
    assert!(speed(WADE, 0.2, 1.8, false) > speed(WADE, 1.0, 1.8, false));
    assert_eq!(step(s, 0.0, -0.05, false, false, DT).mode, DRY);
}

#[test]
fn deep_water_floats_on_the_surface_without_shaking() {
    let s = run(
        Swim {
            y: -1.0,
            mode: WADE,
        },
        0.0,
        -3.5,
        false,
        false,
        3.0,
    );
    assert_eq!(s.mode, SWIM);
    assert_eq!(s.y, -FLOAT);
    let again = step(s, 0.0, -3.5, false, false, DT);
    assert_eq!(again, s, "steady at the surface");
}

#[test]
fn diving_sinks_to_the_bed_and_comes_up_by_itself() {
    let s = run(
        Swim {
            y: -FLOAT,
            mode: SWIM,
        },
        0.0,
        -3.5,
        true,
        false,
        5.0,
    );
    assert_eq!(
        s,
        Swim {
            y: -3.5,
            mode: DIVE
        }
    );
    let half = run(s, 0.0, -3.5, false, false, 2.0);
    assert!(
        half.y > -3.5 && half.y < -FLOAT && half.mode == DIVE,
        "{half:?}"
    );
    let up = run(s, 0.0, -3.5, false, false, 12.0);
    assert_eq!(up.mode, SWIM);
    let fast = run(s, 0.0, -3.5, false, true, 1.0);
    assert!(fast.y > half.y, "rising on purpose is faster");
}

#[test]
fn swimmer_stands_up_near_the_shore_with_hysteresis() {
    let s = Swim {
        y: -FLOAT,
        mode: SWIM,
    };
    assert_eq!(step(s, 0.0, -1.2, false, false, DT).mode, SWIM);
    assert_eq!(step(s, 0.0, -1.1, false, false, DT).mode, WADE);
    assert_eq!(
        step(
            Swim {
                y: -1.2,
                mode: WADE
            },
            0.0,
            -1.3,
            false,
            false,
            DT
        )
        .mode,
        WADE
    );
}

#[test]
fn exits_walk_climb_or_wall() {
    assert_eq!(exit(WADE, -0.3, 0.0, 0.1, false), 1);
    assert_eq!(exit(SWIM, -FLOAT, 0.0, 1.8, false), 2);
    assert_eq!(exit(SWIM, -FLOAT, 0.0, 2.5, false), 0);
    assert_eq!(exit(SWIM, -FLOAT, 0.0, 2.5, true), 2, "quay stairs");
    assert_eq!(exit(SWIM, -FLOAT, 0.0, 4.0, true), 0);
    assert_eq!(exit(DRY, 0.0, f32::NAN, 1.0, false), 0);
    assert_eq!(exit(DIVE, -3.0, 0.0, 1.0, false), 0, "not from the bottom");
}

#[test]
fn flow_pushes_swimmers_more_than_waders() {
    assert_eq!(drift(DRY, (1.0, 0.0)), (0.0, 0.0));
    assert!(drift(SWIM, (1.0, 0.0)).0 > drift(WADE, (1.0, 0.0)).0);
}

#[test]
fn server_judges_heights_and_speeds() {
    assert!(plausible(SWIM, -1.3, 0.0, -3.5));
    assert!(!plausible(SWIM, -1.3, f32::NAN, 0.0));
    assert!(!plausible(DIVE, -6.0, 0.0, -3.5));
    assert!(max_speed(SWIM, 5.0) < 5.0);
    assert!(scooter_speed(false) > max_speed(SWIM, 5.0));
    assert!(scooter_speed(true) > scooter_speed(false));
}

#[test]
fn a_new_number_is_a_jump_but_not_faster_than_one_can() {
    assert!(!new_jump(3, -1, 9.0), "the first number tells of nothing");
    assert!(new_jump(4, 3, 0.82));
    assert!(new_jump(0, 999, 0.82), "numbers start again");
    assert!(!new_jump(4, 4, 9.0));
    assert!(!new_jump(5, 4, 0.2));
}

#[test]
fn pets_wade_swim_or_wait_and_never_sink_into_the_ground() {
    assert_eq!(pet(f32::NAN, 0.0, 0.6, true), (0.0, DRY));
    assert_eq!(pet(0.0, -0.2, 0.6, false), (-0.2, DRY));
    assert_eq!(pet(0.0, -2.0, 0.6, false).1, -1);
    let (y, p) = pet(0.0, -2.0, 0.6, true);
    assert_eq!(p, SWIM);
    assert!(y > -2.0 && y < 0.0);
}
