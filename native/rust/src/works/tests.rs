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
