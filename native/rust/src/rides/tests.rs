use super::plan::{PLANS, Plan};
use super::site::Site;
use super::wheel::Wheel;

const DT: f64 = 0.1;

fn plan() -> Plan {
    PLANS["fahrgeschaefte/mondrad"].clone()
}

fn run(site: &mut Site, seconds: f64, people: &[[f64; 3]]) {
    for _ in 0..(seconds / DT) as usize {
        site.step(DT, people);
    }
}

fn desk(site: &mut Site, name: &str) -> &'static str {
    site.work(name, OPERATOR)
}

/// Runs until the doors are open; the seconds it took.
fn until_open(site: &mut Site, people: &[[f64; 3]]) -> f64 {
    for i in 0..3000 {
        site.step(DT, people);
        if site.wheel.doors == 1.0 {
            return f64::from(i) * DT;
        }
    }
    panic!("never opened");
}

const OPERATOR: [f64; 3] = [9.3, 5.16, 8.2];
const WAITING: [f64; 3] = [0.5, 5.0, 4.5];

#[test]
fn turns_by_itself_and_shuts_its_doors() {
    let mut s = Site::new(plan());
    run(&mut s, 60.0, &[]);
    assert!((s.wheel.speed - 0.62).abs() < 1e-9);
    assert!(s.wheel.shut() && s.wheel.angle > 0.4);
}

#[test]
fn a_turn_takes_about_ten_and_a_half_minutes() {
    let mut s = Site::new(plan());
    run(&mut s, 638.0 + 5.0, &[]);
    let turns = s.wheel.angle / std::f64::consts::TAU;
    assert!((turns - 1.0).abs() < 0.01, "{turns}");
}

#[test]
fn stops_exactly_for_somebody_waiting() {
    let mut s = Site::new(plan());
    run(&mut s, 20.0, &[]);
    let took = until_open(&mut s, &[WAITING]);
    assert!(took < 45.0, "{took}");
    assert!(s.wheel.at_platform(&s.plan));
    let c = s.plan.cabin(s.wheel.lowest(&s.plan), s.wheel.angle);
    assert!(
        c[0].abs() < 1e-3 && (c[1] + s.plan.floor_y - 5.0).abs() < 1e-3,
        "{c:?}"
    );
}

#[test]
fn goes_on_after_a_while_and_brings_the_guest_back() {
    let mut s = Site::new(plan());
    until_open(&mut s, &[WAITING]);
    let cabin = s.wheel.lowest(&s.plan);
    run(&mut s, 14.0, &[]);
    assert!(s.wheel.shut() && s.wheel.speed > 0.0, "left");
    // The guest rides in the cabin all the way round and gets out where it got in.
    let from = s.wheel.angle;
    let mut top: f64 = 0.0;
    loop {
        let c = s.plan.cabin(cabin, s.wheel.angle);
        let guest = [c[0], c[1] + s.plan.floor_y, c[2]];
        top = top.max(guest[1]);
        assert_eq!(s.plan.cabin_at(guest, s.wheel.angle), Some(cabin));
        s.step(DT, &[guest]);
        if s.wheel.doors == 1.0 {
            break;
        }
        assert!(s.wheel.angle - from < 7.0, "never stopped");
    }
    assert!(top > 130.0);
    assert_eq!(s.wheel.lowest(&s.plan), cabin);
    assert!(s.wheel.angle - from > 6.0, "one whole turn");
}

#[test]
fn doors_wait_for_somebody_between_but_not_forever() {
    let mut s = Site::new(plan());
    let between = [0.2, 5.0, 2.9];
    until_open(&mut s, &[between, WAITING]);
    run(&mut s, 12.0, &[between]);
    assert!(s.wheel.doors_open);
    run(&mut s, 16.0, &[between]);
    assert!(!s.wheel.doors_open);
}

#[test]
fn never_moves_with_open_doors() {
    let mut s = Site::new(plan());
    let mut was = s.wheel;
    for i in 0..6000 {
        let people: &[[f64; 3]] = if i % 900 < 400 { &[WAITING] } else { &[] };
        s.step(DT, people);
        if was.doors > 0.0 && s.wheel.doors > 0.0 {
            assert_eq!(was.angle, s.wheel.angle);
        }
        assert!(s.wheel.angle >= was.angle);
        was = s.wheel;
    }
}

#[test]
fn the_desk_stops_opens_and_starts() {
    let mut s = Site::new(plan());
    run(&mut s, 30.0, &[]);
    assert!(!desk(&mut s, "sicherung").is_empty(), "not while it turns");
    assert_eq!(desk(&mut s, "stopp"), "");
    run(&mut s, 60.0, &[]);
    assert!(s.wheel.at_platform(&s.plan) && s.wheel.shut());
    assert_eq!(desk(&mut s, "sicherung"), "");
    run(&mut s, 30.0, &[]);
    assert_eq!(s.wheel.doors, 1.0, "stays open for the operator");
    assert_eq!(desk(&mut s, "start"), "");
    run(&mut s, 12.0, &[]);
    assert!(s.wheel.shut() && s.wheel.speed > 0.5);
}

#[test]
fn the_emergency_stop_latches() {
    let mut s = Site::new(plan());
    run(&mut s, 30.0, &[]);
    desk(&mut s, "nothalt");
    run(&mut s, 2.0, &[]);
    assert!(s.wheel.stands());
    assert!(!desk(&mut s, "start").is_empty());
    desk(&mut s, "nothalt");
    assert_eq!(desk(&mut s, "start"), "");
    run(&mut s, 5.0, &[]);
    assert!(s.wheel.speed > 0.3);
}

#[test]
fn runs_by_itself_again_when_the_operator_is_gone() {
    let mut s = Site::new(plan());
    run(&mut s, 30.0, &[]);
    desk(&mut s, "nothalt");
    run(&mut s, 170.0, &[]);
    assert!(s.wheel.speed > 0.5 && !s.wheel.emergency);
}

#[test]
fn the_lever_changes_the_speed() {
    let mut s = Site::new(plan());
    run(&mut s, 30.0, &[]);
    desk(&mut s, "tempo");
    run(&mut s, 10.0, &[]);
    assert!((s.wheel.speed - 0.9).abs() < 1e-9);
}

#[test]
fn only_somebody_at_the_desk_works_it() {
    let mut s = Site::new(plan());
    assert!(!s.work("start", [30.0, 0.0, 0.0]).is_empty());
    assert!(!desk(&mut s, "rakete").is_empty());
    for switch in s.plan.switches.clone() {
        if switch.name != "sicherung" {
            let mut fresh = Site::new(plan());
            assert_eq!(fresh.work(&switch.name, OPERATOR), "", "{}", switch.name);
        }
    }
}

#[test]
fn clients_see_the_same_motion() {
    let p = plan();
    let mut server = Wheel::default();
    server.run(0.62);
    server.advance(&p, 20.0);
    let (at, _) = server.next_stop(&p);
    server.halt_at(at);
    let mut client: Wheel = serde_json::from_str(&serde_json::to_string(&server).unwrap()).unwrap();
    for _ in 0..600 {
        server.advance(&p, 0.05);
    }
    for _ in 0..1800 {
        client.advance(&p, 1.0 / 60.0);
    }
    assert!((server.angle - client.angle).abs() < 1e-6);
    assert!(server.stands() && client.stands());
}

#[test]
fn nonsense_does_not_move_it() {
    let p = plan();
    let mut w = Wheel::default();
    w.run(0.62);
    w.advance(&p, f64::NAN);
    w.advance(&p, -5.0);
    assert_eq!(w.angle, 0.0);
}
