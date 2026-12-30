use super::plan::{self, Duty, Leg, Person, Stop};
use super::rounds::{Alarm, RUN, pose};
use super::words;

fn duty() -> Duty {
    let stop = |clip: &str, x: f64, alarm: bool| Stop {
        clip: clip.into(),
        at: [x, 0.0, 0.0],
        seat: false,
        to: [x, 1.0],
        stay: 10.0,
        alarm,
    };
    let leg = |x: f64, way: Vec<[f64; 3]>| Leg {
        at: [x, 0.0, 0.0],
        way,
        beside: None,
    };
    Duty {
        person: Person {
            job: "x".into(),
            dress: "x".into(),
            round: vec![stop("a", 0.0, false), stop("b", 20.0, true)],
            alarm_clip: "ruft".into(),
        },
        legs: vec![
            leg(0.0, vec![[10.0, 0.0, 5.0]]),
            leg(20.0, vec![[10.0, 0.0, -5.0]]),
        ],
    }
}

fn step(d: &Duty, alarm: Option<Alarm>, until: f64) -> f64 {
    let dt = 0.05;
    let mut most: f64 = 0.0;
    let mut t = 0.0;
    while t < until {
        let (a, b) = (pose(d, 0, t, alarm).at, pose(d, 0, t + dt, alarm).at);
        let way = (a[0] - b[0]).hypot(a[2] - b[2]);
        most = most.max(way / dt);
        t += dt;
    }
    most
}

#[test]
fn a_round_has_no_jumps() {
    assert!(step(&duty(), None, 200.0) < 1.3);
}

#[test]
fn alarm_brings_everybody_to_their_post_and_back() {
    let d = duty();
    for on in [3.0, 13.0, 25.0, 40.0] {
        for long in [1.0, 45.0] {
            let alarm = Some(Alarm {
                on,
                off: Some(on + long),
            });
            assert!(step(&d, alarm, 300.0) <= RUN + 0.01, "on {on} long {long}");
        }
        let on = Some(Alarm { on, off: None });
        let p = pose(&d, 0, 60.0, on);
        assert_eq!((p.clip.as_deref(), p.at[0]), (Some("ruft"), 20.0));
    }
}

#[test]
fn who_sits_gets_up_in_an_alarm() {
    let mut d = duty();
    d.person.round[1].seat = true;
    d.person.round[1].at[1] = 0.5;
    d.legs[1].beside = Some([20.0, 0.0, 0.8]);
    for on in [3.0, 25.0, 40.0] {
        let alarm = Alarm { on, off: None };
        let p = pose(&d, 0, on + 40.0, Some(alarm));
        assert_eq!((p.at, p.clip.as_deref()), ([20.0, 0.0, 0.8], Some("ruft")));
        let off = Some(on + 50.0);
        assert!(
            step(&d, Some(Alarm { on, off }), 300.0) <= RUN + 0.01,
            "on {on}"
        );
    }
}

#[test]
fn everybody_has_a_way_and_something_to_say() {
    for model in plan::models() {
        for (i, d) in plan::of(model).iter().enumerate() {
            let p = &d.person;
            assert!(words::job(&p.job).is_some(), "{model} {i}: {}", p.job);
            assert_eq!(p.round.len(), d.legs.len(), "{model} {i}");
            assert!(p.round.iter().filter(|s| s.alarm).count() <= 1);
            for (stop, leg) in p.round.iter().zip(&d.legs) {
                assert_eq!(stop.seat, leg.beside.is_some(), "{model} {i}");
            }
            let alarm = Some(Alarm {
                on: 50.0,
                off: Some(90.0),
            });
            assert!(step(d, alarm, 240.0) <= RUN + 0.01, "{model} {i} jumps");
            let most = step(d, None, 240.0);
            assert!(most < 1.35, "{model} {i} jumps: {most:.1} m/s");
        }
    }
}

#[test]
fn all_jobs_answer_in_both_languages() {
    for (name, job) in words::jobs() {
        assert!(job.says.contains_key(words::NORMAL), "{name}");
        for (state, list) in &job.says {
            assert!(words::STATES.contains(&state.as_str()), "{name} {state}");
            let all = list.iter().chain([&job.title]);
            assert!(!list.is_empty() && all.flatten().all(|t| !t.is_empty()));
        }
        assert!(words::answer(name, "gibtsnicht", 7, true).is_some());
    }
}
