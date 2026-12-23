//! Places of single houses, ramps with bends and streets through hills.

mod client;

use client::{Client, temp};
use serde_json::json;

const M: &str = "k";

fn open(name: &str) -> Client {
    let dir = temp(name);
    let mut c = Client::start(&dir);
    c.ok("map_create", json!({"name": "K", "map": M}));
    c
}

#[test]
fn houses_report_what_is_wrong_with_their_place() {
    let mut c = open("spots");
    c.ok(
        "street_add",
        json!({"map": M, "points": [[-150, 0], [150, 0]], "class": "COLLECTOR"}),
    );
    let sea = json!([[250, 250], [350, 250], [350, 350], [250, 350]]);
    c.ok("water_sea", json!({"map": M, "polygon": sea}));
    let at = |x: i32, z: i32| json!({"key": "altstadt/haus_baecker", "x": x, "z": z});
    let list = json!([at(60, 60), at(0, 0), at(300, 300), at(61, 61), at(-60, -60)]);
    let r = c.ok(
        "houses_place",
        json!({"map": M, "houses": list, "skip_bad": true}),
    );
    assert_eq!(r["placed"], 2, "{r}");
    let r = c.ok("houses_place", json!({"map": M, "houses": list}));
    assert_eq!(r["placed"], 5, "{r}");
    let none = json!([{"key": "gibt/es_nicht", "x": 0, "z": 0}]);
    c.err("houses_place", json!({"map": M, "houses": none}));
    let bad = r["problems"].to_string();
    for w in ["roadway", "water", "overlaps house"] {
        assert!(bad.contains(w), "{w}: {bad}");
    }
}

#[test]
fn ramp_with_bends_climbs_evenly() {
    let mut c = open("ramp");
    let line = json!([[0, 0], [200, 0], [200, 100], [0, 100]]);
    c.ok(
        "terrain_brush",
        json!({"map": M, "op": "ramp", "points": line, "radius": 25, "height": 0, "height_end": 50}),
    );
    let p = c.ok(
        "terrain_profile",
        json!({"map": M, "points": line, "step": 50}),
    );
    for s in p["samples"].as_array().expect("samples") {
        let want = s["s"].as_f64().unwrap() / 10.0;
        let y = s["ground"].as_f64().unwrap();
        assert!((y - want).abs() < 1.0, "{s}");
    }
}

#[test]
fn a_tunnel_that_follows_the_terrain_is_not_too_steep() {
    let mut c = open("hill");
    c.ok(
        "terrain_brush",
        json!({"map": M, "op": "raise", "points": [[0, 0]], "radius": 260, "amount": 70}),
    );
    c.ok(
        "street_add",
        json!({"map": M, "points": [[-340, 0], [0, 0], [340, 0]], "heights": [0, null, 0], "class": "MAIN"}),
    );
    let r = c.ok("map_check", json!({"map": M}));
    assert!(!r.to_string().contains("zu_steil"), "{r}");
    let p = c.raw("map_preview", json!({"map": M}));
    assert!(p.to_string().contains("contour_step_m"));
}
