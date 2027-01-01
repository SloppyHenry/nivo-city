use super::device;
use super::lift::{self, GATE_S, Lift};
use super::state::{Layout, Place, Works};

const HERE: Place = Place {
    o: [100.0, 6.0, 50.0],
    x: [1.0, 0.0, 0.0],
    z: [0.0, 0.0, 1.0],
};

fn layout(raw: &str) -> Layout {
    serde_json::from_str(raw).unwrap()
}

fn tower() -> Works {
    let mut w = Works::default();
    let l = layout(r#"{"aufzug":{"at":[0.0,17.25],"halte":[1.0,12.0,88.0]}}"#);
    w.place(vec![("t".into(), l, HERE)]);
    w
}

#[test]
fn a_ride_starts_and_ends_at_its_stops_without_jumps() {
    for (a, b) in [(1.0, 88.0), (88.0, 12.0), (12.0, 1.0)] {
        let end = 2.0 * GATE_S + lift::way_seconds(b - a);
        let mut last = lift::pose(a, b, 0.0);
        assert_eq!((last.y, last.gate_from, last.gate_to), (a, 1.0, 0.0));
        let mut t = 0.0;
        while t < end + 0.1 {
            t += 0.01;
            let p = lift::pose(a, b, t);
            assert!((p.y - last.y).abs() <= 0.0701, "{a} {b} {t}");
            assert!((p.y - last.y) * (b - a) >= -1e-9);
            if p.gate_from > 0.0 {
                assert_eq!(p.y, a);
            }
            if p.gate_to > 0.0 {
                assert!((p.y - b).abs() < 1e-9);
            }
            last = p;
        }
        assert!(last.there && last.y == b && last.gate_to == 1.0);
    }
    assert!(lift::way_seconds(87.0) < 17.0);
}

#[test]
fn calls_are_served_one_after_the_other() {
    let mut l = Lift::new(vec![1.0, 12.0, 88.0]);
    assert!(!l.call(3));
    assert!(l.call(0) && !l.step(0.1));
    assert!(l.call(2) && l.call(1) && l.call(2));
    assert!(l.step(0.1));
    assert_eq!((l.from, l.to), (0, 2));
    let mut rides = vec![];
    for _ in 0..800 {
        if l.step(0.1) {
            rides.push((l.from, l.to));
        }
    }
    assert_eq!(rides, vec![(2, 1)]);
    assert_eq!(l.pose().y, 12.0);
}

#[test]
fn only_somebody_at_the_hoist_can_call_it() {
    let mut w = tower();
    let at = |y: f64, z: f64| [100.0, 6.0 + y, 50.0 + z];
    assert_eq!(w.call("t", 1, at(1.0, 15.0)), "");
    assert_eq!(w.call("t", 2, at(88.0, 19.0)), "");
    let dry = [at(1.0, 17.0)[0], f64::NAN, at(1.0, 17.0)[2]];
    assert_eq!(w.call("t", 0, dry), "", "no height on dry land");
    for bad in [at(1.0, 30.0), at(50.0, 17.0), [f64::NAN, 7.0, 67.0]] {
        assert!(!w.call("t", 1, bad).is_empty());
    }
    assert!(!w.call("t", 9, at(1.0, 15.0)).is_empty());
    assert!(!w.call("x", 1, at(1.0, 15.0)).is_empty());
}

#[test]
fn placing_again_keeps_the_ride() {
    let mut w = tower();
    w.call("t", 2, [100.0, 7.0, 66.0]);
    w.step(0.1, &[], &[]);
    let before = w.view();
    let l = layout(r#"{"aufzug":{"at":[0.0,17.25],"halte":[1.0,12.0,88.0]}}"#);
    w.place(vec![("t".into(), l, HERE)]);
    assert_eq!(w.view(), before);
    assert_eq!(w.view()[0]["nach"], 2);
}

#[test]
fn the_boom_opens_for_a_car_and_closes_behind_it() {
    let mut w = Works::default();
    let l = layout(
        r#"{"schranken":[{"at":[5.05,-3.575],"breite_m":5.6},{"at":[-5.05,-3.575],"breite_m":5.6}]}"#,
    );
    w.place(vec![("g".into(), l, HERE)]);
    let up = |w: &Works| w.view()[0]["schranken"].to_string();
    w.take_changed();
    w.step(0.1, &[], &[[105.0, 6.0, 46.4]]);
    assert_eq!((up(&w).as_str(), w.take_changed()), ("[0,0]", false));
    let mut z = 30.0;
    let mut seen = false;
    while z > -30.0 {
        z -= 0.5;
        w.step(0.1, &[[105.0, 6.0, 46.425 + z]], &[]);
        seen |= up(&w) == "[1,0]";
        if z.abs() < 3.0 {
            assert_eq!(up(&w), "[1,0]");
        }
    }
    assert!(seen && w.take_changed());
    assert_eq!(up(&w), "[0,0]");
}

const HALL: &str = r#"{"geraete":[
    {"name":"kran","at":[-28.0,7.0,8.0],"stellungen":[[0,0,0],[-4,-9,-9],[-20,-5,0]]},
    {"name":"deckel","at":[-28.0,7.0,8.0],"stellungen":[[0,0,0],[2,-1,40]],"achse":[0,1,0],"sperre":"kran"},
    {"name":"leistung","at":[0.0,0.0,0.0],"stellungen":[[0,0,0],[0,0,0],[0,0,0]],"start":2},
    {"name":"aus","at":[2.0,0.0,0.0],"stellungen":[[0,0,0],[0,0,0]],"dauer_s":3,"setzt":["leistung",0]},
    {"name":"tor","at":[4.0,0.0,0.0],"stellungen":[[0,0,0]],"schranken":true}]}"#;

fn hall() -> Works {
    let mut w = Works::default();
    let gate = layout(r#"{"schranken":[{"at":[0.0,0.0],"breite_m":5.6}]}"#);
    let away = Place {
        o: [300.0, 6.0, 50.0],
        ..HERE
    };
    w.place(vec![
        ("h".into(), layout(HALL), HERE),
        ("g".into(), gate, away),
    ]);
    w
}

fn stand(w: &Works, name: &str) -> (i64, i64) {
    let v = &w.view()[0]["geraete"][name];
    (v[0].as_i64().unwrap(), v[1].as_i64().unwrap())
}

#[test]
fn a_crane_lifts_its_hook_before_it_travels() {
    let plan = &layout(HALL).devices[0];
    for (a, b) in [(0, 1), (1, 2), (2, 0)] {
        let end = device::seconds(plan, a, b);
        let mut last = device::pose(plan, a, b, 0.0);
        assert_eq!(last[..3], plan.spots[a]);
        let mut t = 0.0;
        while t < end {
            t += 0.05;
            let p = device::pose(plan, a, b, t);
            let flat = (p[0] - last[0]).hypot(p[2] - last[2]);
            assert!(flat < 0.2 && (p[1] - last[1]).abs() < 0.11, "{a} {b} {t}");
            // One step may hold the end of the way and the start of the lowering.
            let low = p[1].max(last[1]) < -1e-6;
            assert!(flat < 1e-9 || !low, "travels with the hook up");
            last = p;
        }
        assert_eq!(device::pose(plan, a, b, end + 0.1)[..3], plan.spots[b]);
    }
}

#[test]
fn machines_answer_only_at_their_desk_and_one_after_the_other() {
    let mut w = hall();
    let desk = [72.0, 13.0, 58.5];
    assert!(!w.work("h", "kran", [72.0, 6.0, 58.5]).is_empty());
    assert!(!w.work("h", "kran", [80.0, 13.0, 58.5]).is_empty());
    assert!(!w.work("h", "gibtsnicht", desk).is_empty());
    assert_eq!(w.work("h", "kran", desk), "");
    assert_eq!(stand(&w, "kran"), (0, 1));
    assert!(!w.work("h", "kran", desk).is_empty(), "still on its way");
    w.step(60.0, &[], &[]);
    assert!(!w.work("h", "deckel", desk).is_empty(), "locked");
    for _ in 0..2 {
        assert_eq!(w.work("h", "kran", desk), "");
        w.step(60.0, &[], &[]);
    }
    assert_eq!(stand(&w, "kran"), (2, 0));
    assert_eq!(w.work("h", "deckel", desk), "");
}

#[test]
fn the_emergency_stop_shuts_the_power_down_and_goes_back() {
    let mut w = hall();
    assert_eq!(stand(&w, "leistung"), (2, 2));
    assert_eq!(w.work("h", "aus", [102.0, f64::NAN, 50.0]), "");
    assert_eq!(stand(&w, "leistung"), (2, 0));
    w.take_changed();
    w.step(3.1, &[], &[]);
    assert!(w.take_changed());
    assert_eq!(stand(&w, "aus"), (1, 0));
}

#[test]
fn the_desk_opens_the_nearest_gate_for_a_while() {
    let mut w = hall();
    let up = |w: &Works| w.view()[1]["schranken"].to_string();
    assert_eq!(w.work("h", "tor", [104.0, 6.0, 50.0]), "");
    w.step(0.1, &[], &[]);
    assert_eq!(up(&w), "[1]");
    for _ in 0..300 {
        w.step(0.1, &[], &[]);
    }
    assert_eq!(up(&w), "[0]");
}

#[test]
fn a_wind_turbine_turns_for_everyone_and_its_levers_turn_with_the_nacelle() {
    let raw: std::collections::BTreeMap<String, Layout> =
        serde_json::from_str(include_str!("works.json")).unwrap();
    let place = Place {
        o: [100.0, 0.0, 100.0],
        x: [1.0, 0.0, 0.0],
        z: [0.0, 0.0, 1.0],
    };
    let mut w = Works::default();
    w.weather(0.5, 0.0);
    let model = raw["arbeit/windkraftanlage"].clone();
    w.place(vec![("w".into(), model, place)]);
    for _ in 0..600 {
        w.step(0.1, &[], &[]);
    }
    let rotor =
        |w: &Works| -> Vec<f64> { serde_json::from_value(w.view()[0]["wind"].clone()).unwrap() };
    let r = rotor(&w);
    assert!(r[1] > 1.0, "{r:?}");
    let (sin, cos) = r[2].sin_cos();
    let desk = |x: f64, z: f64| [100.0 + x * cos + z * sin, 78.25, 100.0 - x * sin + z * cos];
    assert!(!w.work("w", "bremse", desk(-0.95, -4.1)).is_empty());
    assert_eq!(w.work("w", "bremse", desk(0.95, 1.6)), "");
    for _ in 0..80 {
        w.step(0.1, &[], &[]);
    }
    assert_eq!(rotor(&w)[1], 0.0);
    w.take_changed();
    w.step(8.1, &[], &[]);
    assert!(w.take_changed(), "news from time to time");
}

#[test]
fn a_button_moves_a_round_dome_the_short_way() {
    let mut w = Works::default();
    let l = layout(
        r#"{"geraete":[
        {"name":"dome","at":[0,0,0],"stellungen":[[0,0,0],[0,0,120],[0,0,240]],"achse":[0,1,0],"rund":true},
        {"name":"tube","at":[0,0,0],"stellungen":[[0,0,0],[0,0,24]],"achse":[1,0,0]},
        {"name":"back","at":[0,0,0],"stellungen":[[0,0,0],[0,0,0]],"dauer_s":1,"schiebt":["dome",-1]},
        {"name":"down","at":[0,0,0],"stellungen":[[0,0,0],[0,0,0]],"dauer_s":1,"schiebt":["tube",-1]},
        {"name":"star","at":[0,0,0],"stellungen":[[0,0,0],[0,0,0]],"dauer_s":1,"stellt":[["dome",1],["tube",1]]}
        ]}"#,
    );
    let dome = l.devices[0].clone();
    w.place(vec![("s".into(), l, HERE)]);
    let me = [100.0, 6.0, 50.0];
    assert_eq!(w.work("s", "down", me), "Weiter geht es nicht");
    assert_eq!(w.work("s", "back", me), "");
    assert_eq!(stand(&w, "dome"), (0, 2));
    assert_ne!(w.work("s", "star", me), "", "the dome still turns");
    assert_eq!(stand(&w, "tube"), (0, 0), "nothing moves halfway");
    w.step(20.0, &[], &[]);
    assert_eq!(w.work("s", "star", me), "");
    assert_eq!((stand(&w, "dome").1, stand(&w, "tube").1), (1, 1));
    let half = device::pose(&dome, 0, 2, 5.0)[2];
    assert!((half + 60.0).abs() < 1e-6, "{half}");
}
