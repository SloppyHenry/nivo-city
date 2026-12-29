//! The subway over MCP: building, refusing with reasons, lines, removing, check and picture.

mod client;

use client::{Client, temp};
use serde_json::{Value, json};

const M: &str = "u";

/// A main street along x, 32 m wide with its sidewalks.
fn open(name: &str) -> Client {
    let mut c = Client::start(&temp(name));
    c.ok("map_create", json!({"name": "U", "map": M}));
    street(&mut c, json!([[-450, 0], [450, 0]]), "MAIN");
    c
}

fn street(c: &mut Client, points: Value, class: &str) {
    c.ok(
        "street_add",
        json!({"map": M, "points": points, "class": class}),
    );
}

fn station(c: &mut Client, x: i32, z: i32, name: &str) -> i64 {
    let r = c.ok(
        "metro_station_add",
        json!({"map": M, "x": x, "z": z, "name": name}),
    );
    r["station"]["id"].as_i64().expect("id")
}

fn info(c: &mut Client) -> Value {
    c.ok("metro_info", json!({"map": M}))
}

fn len(v: &Value) -> usize {
    v.as_array().expect("list").len()
}

#[test]
fn three_stations_become_a_line_that_is_saved() {
    let mut c = open("metro_line");
    let r = c.ok(
        "metro_station_add",
        json!({"map": M, "x": -300, "z": 5, "name": "Westtor"}),
    );
    assert_eq!(
        (r["station"]["z"].as_f64(), len(&r["station"]["exits"])),
        (Some(0.0), 4),
        "{r}"
    );
    assert_eq!(r["moved_m"], 5.0, "{r}");
    let a = r["station"]["id"].as_i64().expect("id");
    let b = station(&mut c, 0, 0, "Mitte");
    let d = station(&mut c, 300, 0, "Osttor");
    let i = info(&mut c);
    assert_eq!(
        (len(&i["stations"]), len(&i["tracks"]), len(&i["findings"])),
        (3, 2, 0),
        "{i}"
    );
    assert_eq!(i["lines"][0]["stops"], json!([a, b, d]), "{i}");
    let l = c.ok(
        "metro_line_set",
        json!({"map": M, "line": i["lines"][0]["id"], "name": "U7", "color": "#FF2FD0", "headway": 150, "train": "modern"}),
    );
    assert_eq!(l["line"]["train"], "modern", "{l}");
    let e = c.err(
        "metro_line_set",
        json!({"map": M, "line": i["lines"][0]["id"], "train": "dampf"}),
    );
    assert!(e.contains("nachtlinie"), "{e}");
    assert_eq!(
        (&l["line"]["name"], &l["line"]["color"]),
        (&json!("U7"), &json!("ff2fd0")),
        "{l}"
    );
    let e = c.err(
        "metro_line_set",
        json!({"map": M, "line": i["lines"][0]["id"], "headway": 60}),
    );
    assert!(
        e.contains("Bei 60 s Takt") && e.contains(" s passt es"),
        "{e}"
    );
    let o = c.ok("map_overview", json!({"map": M}));
    assert_eq!(o["subway"]["stations"], 3, "{o}");
    let near = c.ok(
        "map_region",
        json!({"map": M, "area": {"x0": -50, "z0": -50, "x1": 50, "z1": 50}}),
    );
    assert_eq!(near["subway_stations"][0]["name"], "Mitte", "{near}");
    c.ok("map_save", json!({"map": M}));
    // One step per call: undo takes the name of the line back, redo brings it again.
    c.ok("map_undo", json!({"map": M}));
    assert_eq!(info(&mut c)["lines"][0]["name"], "U1");
}

#[test]
fn a_bad_place_is_refused_with_reason_and_a_better_one() {
    let mut c = open("metro_bad");
    c.ok(
        "houses_place",
        json!({"map": M, "houses": [{"key": "altstadt/haus_baecker", "x": 0, "z": 130}]}),
    );
    let e = c.err("metro_station_add", json!({"map": M, "x": 0, "z": 130}));
    assert!(
        e.contains("unter einem Haus") && e.contains("It fits at x"),
        "{e}"
    );
    assert_eq!(
        info(&mut c)["stations"],
        json!([]),
        "nothing is kept of a refused step"
    );
    let sea = json!([[-450, 200], [450, 200], [450, 450], [-450, 450]]);
    c.ok("water_sea", json!({"map": M, "polygon": sea}));
    let e = c.err("metro_station_add", json!({"map": M, "x": 0, "z": 320}));
    assert!(e.contains("Wasser"), "{e}");
    c.ok(
        "terrain_brush",
        json!({"map": M, "op": "ramp", "points": [[-300, -300], [300, -300]], "radius": 40, "height": 0, "height_end": 40}),
    );
    let e = c.err("metro_station_add", json!({"map": M, "x": 0, "z": -300}));
    assert!(e.contains("zu schräg"), "{e}");
    for bad in [
        json!({"modules": 9}),
        json!({"wall": "gold"}),
        json!({"x": "links"}),
    ] {
        let mut a = json!({"map": M, "x": 0, "z": 0});
        a.as_object_mut()
            .expect("object")
            .extend(bad.as_object().expect("object").clone());
        c.err("metro_station_add", a);
    }
}

#[test]
fn tracks_follow_points_and_refuse_what_is_too_steep_or_tight() {
    let mut c = open("metro_track");
    street(&mut c, json!([[-450, 250], [450, 250]]), "MAIN");
    let add = |c: &mut Client, x: i32, z: i32| {
        let r = c.ok(
            "metro_station_add",
            json!({"map": M, "x": x, "z": z, "connect": false}),
        );
        r["station"]["id"].as_i64().expect("id")
    };
    let (a, b) = (add(&mut c, -200, 0), add(&mut c, 200, 0));
    let e = c.err(
        "metro_track_add",
        json!({"map": M, "from": a, "to": b, "points": [[0, 0]], "depths": [30]}),
    );
    assert!(e.contains("zu steil") && e.contains("4 %"), "{e}");
    let e = c.err(
        "metro_track_add",
        json!({"map": M, "from": a, "to": b, "points": [[0, 0], [10, 90], [20, 0]]}),
    );
    assert!(e.contains("Bogen zu eng") && e.contains("60 m"), "{e}");
    let r = c.ok(
        "metro_track_add",
        json!({"map": M, "from": a, "to": b, "points": [[0, 0]], "depths": [9]}),
    );
    assert!(
        (r["track"]["deepest_rail_y"].as_f64().expect("y") + 9.0).abs() < 0.3,
        "{r}"
    );
    assert_eq!(r["lines"][0]["stops"], json!([a, b]), "{r}");
    let e = c.err("metro_track_add", json!({"map": M, "from": a, "to": b}));
    assert!(e.contains("replace=true"), "{e}");
    c.ok(
        "metro_track_add",
        json!({"map": M, "from": a, "to": b, "replace": true}),
    );
    c.err("metro_track_add", json!({"map": M, "from": a, "to": 99}));
    c.err("metro_track_add", json!({"map": M, "from": a, "to": a}));
    // Around the corner to the other street.
    let d = add(&mut c, 0, 250);
    let r = c.ok("metro_track_add", json!({"map": M, "from": b, "to": d}));
    assert!(
        r["track"]["min_radius"].as_f64().expect("a curve") >= 60.0,
        "{r}"
    );
    assert_eq!(info(&mut c)["findings"], json!([]));
}

#[test]
fn a_track_dives_below_a_river() {
    let mut c = open("metro_river");
    c.ok(
        "water_river",
        json!({"map": M, "points": [[0, -400], [0, 400]], "width": 20}),
    );
    for x in [-230, 230] {
        station(&mut c, x, 0, "Ufer");
    }
    let i = info(&mut c);
    assert_eq!((len(&i["tracks"]), len(&i["findings"])), (1, 0), "{i}");
    assert!(
        i["tracks"][0]["deepest_rail_y"].as_f64().expect("y") < -7.0,
        "{i}"
    );
}

#[test]
fn moving_and_removing_keep_the_rest_in_order() {
    let mut c = open("metro_remove");
    let ids = [-300, 0, 300].map(|x| station(&mut c, x, 0, "Halt"));
    let r = c.ok(
        "metro_station_change",
        json!({"map": M, "station": ids[1], "to_x": 40, "to_z": 0, "name": "Neu", "exits": ["a", "d"], "wall": "glas"}),
    );
    let s = &r["station"];
    assert_eq!(
        (s["x"].as_f64(), len(&s["exits"]), len(&s["tracks"])),
        (Some(40.0), 2, 2),
        "{r}"
    );
    c.err(
        "metro_station_change",
        json!({"map": M, "station": ids[1], "to_x": 290, "to_z": 0}),
    );
    let r = c.ok(
        "metro_station_change",
        json!({"map": M, "station": ids[1], "exits_auto": true}),
    );
    assert_eq!(len(&r["station"]["exits"]), 4, "{r}");
    let r = c.ok(
        "metro_remove",
        json!({"map": M, "kind": "station", "id": ids[1]}),
    );
    assert_eq!(
        (&r["subway"]["tracks"], &r["findings"]),
        (&json!(1), &json!([])),
        "{r}"
    );
    let i = info(&mut c);
    assert_eq!(i["lines"][0]["stops"], json!([ids[0], ids[2]]), "{i}");
    c.err(
        "metro_remove",
        json!({"map": M, "kind": "station", "id": ids[1]}),
    );
    let track = i["tracks"][0]["id"].clone();
    let r = c.ok(
        "metro_remove",
        json!({"map": M, "kind": "track", "id": track}),
    );
    assert!(
        r["findings"].to_string().contains("fehlt die Strecke"),
        "{r}"
    );
    let f = c.ok("map_check", json!({"map": M}));
    assert_eq!(f["by_kind"]["ubahn_ohne_strecke"], 1, "{f}");
    c.ok(
        "metro_remove",
        json!({"map": M, "kind": "line", "id": i["lines"][0]["id"]}),
    );
}

#[test]
fn the_picture_shows_the_subway() {
    let mut c = open("metro_picture");
    let picture = |c: &mut Client| {
        let r = c.raw(
            "map_preview",
            json!({"map": M, "size": 256, "findings": false}),
        );
        r["content"].to_string()
    };
    let before = picture(&mut c);
    station(&mut c, -200, 0, "A");
    station(&mut c, 200, 0, "B");
    assert_ne!(before, picture(&mut c));
}
