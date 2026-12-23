//! What the map editor adds: view rays, stairs, lines and repairs.

use super::check::{Kind, check};
use super::doc::Doc;
use super::edit::Edit;
use super::mend::headway_step;
use super::shift::What;
use super::site::Site;
use super::snap::Way;
use super::tests::{R, hall, town, wish};
use super::tests_site::street;
use super::view::View;
use crate::map_check::input::House;
use crate::map_check::water::Water;

fn line_of(xs: &[f64]) -> (Edit, Doc) {
    let mut e = town(Way::Click);
    let mut doc = Doc::default();
    for x in xs {
        e.hall_to([*x, 0.0], R, &wish(0.0, true));
        e.hall_click();
        doc = doc.merged(&e.net, &e.site);
    }
    (e, doc)
}

#[test]
fn a_view_ray_hits_parts_at_their_own_depth() {
    let (mut e, _) = line_of(&[-250.0, 250.0]);
    let id = e.net.tracks[0].id;
    let low = e.sink(What::Track(id, 0, 218.0), -6.0).expect("depth");
    let v = View::new(&e);
    let (x, z, y) = (v.points[0][2], v.points[0][3], v.points[0][4]);
    assert!((y - low).abs() < 1e-6 && low < -11.0, "{y} {low}");
    // A slanting ray through the deep point passes the usual height far beside it.
    let ray = |to: [f64; 3]| move |h: f64| [to[0], to[2] + (h - to[1])];
    let hit = v
        .pick(&e.net.stations, &ray([x, y, z]), 3.0)
        .expect("point");
    assert_eq!((hit.0, hit.1), (What::Point(id, 0), y));
    let s = &e.net.stations[1];
    let hit = v.pick(&e.net.stations, &ray([s.x + 20.0, s.y, 0.0]), 3.0);
    assert_eq!(hit.expect("station").0, What::Station(s.id));
    let hit = v.pick(&e.net.stations, &ray([-150.0, -6.2, 2.0]), 3.0);
    assert!(
        matches!(hit, Some((What::Track(t, 0, _), _)) if t == id),
        "{hit:?}"
    );
    assert!(
        v.pick(&e.net.stations, &ray([-150.0, -6.2, 60.0]), 3.0)
            .is_none()
    );
    // The long section finds the same piece again.
    let last = v.strips.len() - 1;
    assert_eq!(
        v.place(id, v.length.max(300.0)),
        Some(What::Track(id, last, 300.0))
    );
}

#[test]
fn a_dragged_station_turns_along_the_street() {
    let mut e = town(Way::Click);
    hall(&mut e, [-300.0, 0.0], 0.0);
    e.drag_start(What::Station(1), [-300.0, 0.0]);
    e.drag_to([2.0, 300.0], R, false);
    let s = &e.shown.stations[0];
    assert!(s.x.abs() < 1e-6 && (s.h.abs() - std::f64::consts::FRAC_PI_2).abs() < 1e-9);
    e.drag_to([-300.0, 1.0], R, false);
    assert!(e.shown.stations[0].h.abs() < 1e-9);
    e.drag_to([-300.0, 200.0], R, false);
    assert!(
        e.shown.stations[0].h.abs() < 1e-9,
        "free ground keeps the heading"
    );
}

#[test]
fn lines_take_and_leave_stations() {
    let (_, mut doc) = line_of(&[-400.0, -150.0, 150.0]);
    let id = doc.services[0].id;
    let all = doc.services[0].stops.clone();
    assert!(doc.toggle_stop(id, all[0]));
    assert_eq!(doc.services[0].stops, all[1..]);
    assert!(doc.toggle_stop(id, all[0]));
    assert_eq!(
        doc.services[0].stops, all,
        "goes back to the end it touches"
    );
    let two = doc.start(vec![all[1]]).expect("line");
    assert!(!doc.toggle_stop(two, all[1]), "the last stop stays");
    assert_eq!(doc.line_mut(two).expect("line").name, "U2");
    assert_eq!(
        [headway_step(120.0, 1), headway_step(100.0, -1)],
        [135.0, 90.0]
    );
    assert_eq!(
        [headway_step(30.0, -1), headway_step(600.0, 1)],
        [30.0, 600.0]
    );
}

#[test]
fn simple_findings_can_be_put_right() {
    let (e, mut doc) = line_of(&[-300.0, 0.0]);
    let id = doc.halls[0].station.id;
    let house = House {
        x: -328.0,
        z: 16.5,
        rot: 0.0,
        hx: 6.0,
        hz: 6.0,
    };
    let main = street(&[[-600.0, 0.0, 0.0], [600.0, 0.0, 0.0]]);
    let site = Site::new(Water::default(), &[main], &[house]);
    let all = check(&doc, &site);
    assert_eq!(
        all.iter().map(|f| f.kind).collect::<Vec<_>>(),
        vec![Kind::House]
    );
    assert!(doc.mend(&all[0], &site) && check(&doc, &site).is_empty());
    assert!(!doc.mend(&all[0], &site), "nothing left to do");
    // Stairs chosen by hand stay as they are, also when the station moves.
    assert!(doc.toggle_exit(id, 3) && !doc.toggle_exit(id, 4));
    let chosen = doc.halls[0].exits.clone();
    let mut net = e.net.clone();
    let mut s = net.station(id).cloned().expect("station");
    s.x += 5.0;
    net.set_station(s);
    assert_eq!(doc.merged(&net, &site).halls[0].exits, chosen);
}
