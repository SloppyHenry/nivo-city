//! Changing instead of removing, and the tools for shores, districts and map options.

mod client;

use client::{Client, temp};
use serde_json::{Value, json};

const M: &str = "k";

fn open(name: &str) -> Client {
    let dir = temp(name);
    let mut c = Client::start(&dir);
    c.ok("map_create", json!({"name": "K", "map": M}));
    c
}

fn region(c: &mut Client) -> Value {
    let all = json!({"x0": -2000, "z0": -2000, "x1": 2000, "z1": 2000});
    c.ok("map_region", json!({"map": M, "area": all, "limit": 5000}))
}

fn cross(c: &mut Client) {
    for p in [[[-150, 0], [150, 0]], [[0, -150], [0, 150]]] {
        c.ok(
            "street_add",
            json!({"map": M, "points": p, "class": "COLLECTOR"}),
        );
    }
}

#[test]
fn roundabout_takes_streets_with_heights_that_lie_flat() {
    let mut c = open("flat");
    for (p, h) in [
        (
            [[-300, 0], [100, 0], [200, 0], [300, 0]],
            json!([0, 0, 6, 6]),
        ),
        (
            [[0, -300], [0, -200], [0, -100], [0, 300]],
            json!([0, 0, 0, 0]),
        ),
    ] {
        c.ok(
            "street_add",
            json!({"map": M, "points": p, "heights": h, "class": "MAIN"}),
        );
    }
    let r = c.ok("roundabout_add", json!({"map": M, "x": 0, "z": 0}));
    assert_eq!(r["arms"], 4, "{r}");
    let e = c.err("roundabout_add", json!({"map": M, "x": 200, "z": 0}));
    assert!(e.contains("no street on the ground"), "{e}");
}

#[test]
fn rows_follow_the_flat_part_of_a_raised_street() {
    let mut c = open("runs");
    c.ok(
        "street_add",
        json!({"map": M, "points": [[-300, 0], [0, 0], [150, 0], [300, 0]],
            "heights": [0, 0, 6, 6], "class": "MAIN"}),
    );
    c.ok("houses_along_street", json!({"map": M}));
    c.ok(
        "furniture_along_street",
        json!({"map": M, "key": "strasse/parkbank", "spacing": 20}),
    );
    let r = region(&mut c);
    for k in ["houses", "plants"] {
        let l = r[k].as_array().expect("list");
        assert!(l.len() > 5, "{k}: {}", l.len());
        assert!(l.iter().all(|h| h["x"].as_f64() < Some(35.0)), "{k}: {l:?}");
    }
}

#[test]
fn streets_change_in_place() {
    let mut c = open("streets");
    cross(&mut c);
    let net = c.ok("street_network", json!({"map": M}));
    assert_eq!(net["segments"].as_array().expect("list").len(), 4, "{net}");
    let sid = &net["segments"][0]["id"];
    c.ok(
        "street_change",
        json!({"map": M, "segments": [sid], "class": "MAIN", "name": "Ring"}),
    );
    let mid = net["nodes"].as_array().expect("list").iter();
    let mid = mid.clone().find(|n| n["degree"] == 4).expect("junction");
    let r = c.ok(
        "street_node_move",
        json!({"map": M, "node": mid["id"], "to_x": 20, "to_z": 10}),
    );
    assert_eq!(r["joined"], false);
    let net = c.ok("street_network", json!({"map": M}));
    let s = &net["segments"][0];
    assert_eq!((&s["class"], &s["name"]), (&json!("MAIN"), &json!("Ring")));
    let at = net["nodes"].as_array().expect("list").iter();
    let at = at.clone().find(|n| n["id"] == mid["id"]).expect("node");
    assert_eq!(
        (at["x"].as_f64(), at["z"].as_f64()),
        (Some(20.0), Some(10.0))
    );
    // An end dropped on another street becomes a junction there.
    c.ok(
        "street_add",
        json!({"map": M, "points": [[60, 60], [60, 120]]}),
    );
    let on = c.ok(
        "street_node_move",
        json!({"map": M, "x": 60, "z": 60, "to_x": 75, "to_z": 6}),
    );
    assert_eq!(on["joined"], true, "{on}");
    c.err(
        "street_change",
        json!({"map": M, "segments": [999], "name": "x"}),
    );
}

#[test]
fn roundabout_ends_the_streets_at_its_rim() {
    let mut c = open("round");
    cross(&mut c);
    let r = c.ok(
        "roundabout_add",
        json!({"map": M, "x": 0, "z": 0, "radius": 16, "name": "Rund"}),
    );
    assert_eq!(r["arms"], 4, "{r}");
    let net = c.ok("street_network", json!({"map": M}));
    assert_eq!(net["segments"].as_array().expect("list").len(), 4);
    let ends = net["nodes"].as_array().expect("list").iter().filter(|n| {
        let d = n["x"].as_f64().unwrap().hypot(n["z"].as_f64().unwrap());
        (d - 16.0).abs() < 0.1
    });
    assert_eq!(ends.count(), 4, "{net}");
    let check = c.ok("map_check", json!({"map": M}));
    assert_eq!(check["by_kind"].get("insel"), None, "{check}");
    let plants = region(&mut c)["plants"].as_array().expect("plants").len();
    assert_eq!(plants, 8, "tree and bushes in the middle");
    c.err("roundabout_add", json!({"map": M, "x": 5, "z": 0}));
    c.err("roundabout_add", json!({"map": M, "x": 100, "z": 100}));
    assert_eq!(
        c.ok("roundabout_remove", json!({"map": M, "x": 0, "z": 0}))["removed"],
        1
    );
}

#[test]
fn placed_things_change_in_place() {
    let mut c = open("items");
    cross(&mut c);
    let square = json!([[2, 2], [140, 2], [140, 140], [2, 140]]);
    c.ok(
        "zone_add",
        json!({"map": M, "polygon": square, "art": "wohnen", "name": "Alt"}),
    );
    c.ok("items_change", json!({"map": M, "category": "zones", "index": 0, "name": "Neu", "art": "gewerbe", "density": 0.5, "floors_max": 8}));
    let filled = c.ok("zone_fill", json!({"map": M}));
    assert!(filled["zones"][0]["placed"].as_u64() > Some(1), "{filled}");
    let all = region(&mut c);
    assert_eq!(all["zones"][0]["name"], "Neu");
    for h in all["houses"].as_array().expect("houses") {
        let (x, z) = (h["x"].as_f64().unwrap(), h["z"].as_f64().unwrap());
        assert!(x > 0.0 && z > 0.0, "only inside the zone: {h}");
    }
    let far = c.ok(
        "items_change",
        json!({"map": M, "category": "houses", "index": 0, "to_x": 0, "to_z": 0}),
    );
    assert!(
        far["warning"].is_string(),
        "house on the street is reported: {far}"
    );
    c.ok("stop_add", json!({"map": M, "art": "bus", "x": 60, "z": 5}));
    c.err("stop_add", json!({"map": M, "art": "bus", "x": 63, "z": 5}));
    c.ok(
        "items_change",
        json!({"map": M, "category": "stops", "index": 0, "dx": -20, "dz": 4, "art": "taxi"}),
    );
    let stop = region(&mut c)["stops"][0].clone();
    assert_eq!(
        (&stop["x"], &stop["z"], &stop["art"]),
        (&json!(40.0), &json!(0.0), &json!("taxi"))
    );
    let lot = json!([[-60, 20], [-30, 20], [-30, 50], [-60, 50]]);
    c.ok(
        "place_add",
        json!({"map": M, "art": "parkplatz", "polygon": lot}),
    );
    c.ok(
        "items_change",
        json!({"map": M, "category": "places", "index": 0, "direction": 45, "name": "P1"}),
    );
    c.err(
        "items_change",
        json!({"map": M, "category": "places", "index": 0, "art": "laden"}),
    );
    c.ok("player_start_set", json!({"map": M, "x": 100, "z": 0}));
    c.ok(
        "player_start_set",
        json!({"map": M, "x": -100, "z": 0, "extra": true, "name": "West"}),
    );
    assert_eq!(
        c.ok("player_start_choose", json!({"map": M, "index": 0}))["name"],
        "West"
    );
    assert_eq!(
        region(&mut c)["starts"][0]["x"],
        json!(100.0),
        "the old one takes its place"
    );
}

#[test]
fn furniture_stands_on_the_sidewalk() {
    let mut c = open("furniture");
    cross(&mut c);
    let n = c.ok(
        "furniture_along_street",
        json!({"map": M, "key": "strasse/laterne_alt", "spacing": 30}),
    );
    assert!(n["placed"].as_u64() >= Some(16), "{n}");
    let one = json!([{"key": "strasse/parkbank", "x": 60, "z": 8}]);
    let r = c.ok("furniture_place", json!({"map": M, "items": one}));
    assert_eq!(r["placed"][0]["rot"], 0.0, "looks to the street: {r}");
    c.err(
        "furniture_place",
        json!({"map": M, "items": [{"key": "baeume/x", "x": 0, "z": 0}]}),
    );
    let g = json!({"map": M, "x": 80, "z": 80, "radius": 40, "preset": "wald"});
    assert!(c.ok("plants_grow", g.clone())["placed"].as_u64() > Some(20));
    assert_eq!(c.ok("plants_grow", g)["placed"], 0, "twice adds nothing");
}

#[test]
fn shores_dams_and_options() {
    let mut c = open("shore");
    let sea = json!([[-400, -400], [-200, -400], [-200, 400], [-400, 400]]);
    c.ok("water_sea", json!({"map": M, "polygon": sea}));
    let w = c.ok(
        "shore_wall",
        json!({"map": M, "points": [[-198, -100], [-198, 100]], "kind": "kai"}),
    );
    assert_eq!(w["water_level"], -0.4, "{w}");
    let b = json!([[-205, 150], [-150, 150], [-150, 200], [-205, 200]]);
    let b = c.ok("harbour_basin", json!({"map": M, "polygon": b}));
    assert_eq!(b["open_edges"], json!([3]), "{b}");
    c.err("dam", json!({"map": M, "points": [[50, 0], [80, 0]]}));
    for x in [100, 300] {
        let line = json!([[x, -300], [x, 300]]);
        c.ok(
            "terrain_brush",
            json!({"map": M, "op": "raise", "points": line, "radius": 70, "amount": 40}),
        );
    }
    c.ok("terrain_brush", json!({"map": M, "op": "ramp", "points": [[200, -250], [200, 100]], "radius": 60, "height": 20, "height_end": 0}));
    let d = c.ok(
        "dam",
        json!({"map": M, "points": [[120, 0], [280, 0]], "rise": 8}),
    );
    assert!(d["lake_m2"].as_f64() > Some(1000.0), "{d}");
    c.ok("map_save", json!({"map": M}));
    let gone = c.ok(
        "water_remove",
        json!({"map": M, "x": -170, "z": 170, "radius": 2}),
    );
    assert_eq!(gone["removed"], 1);
    for op in ["noise", "erosion", "plateau", "level", "soil"] {
        c.ok(
            "terrain_brush",
            json!({"map": M, "op": op, "points": [[0, 300]], "height": 5, "soil": "Wald"}),
        );
    }
    let o = c.ok(
        "map_options",
        json!({"map": M, "hour": 2, "weather": "nebel", "edge": "berge"}),
    );
    assert_eq!(
        (&o["umgebung"]["uhrzeit"], &o["rand"]["art"]),
        (&json!(2.0), &json!("berge"))
    );
    c.err("map_options", json!({"map": M, "hour": 12}));
    c.err(
        "map_options",
        json!({"map": M, "weather": "schnee", "season": "sommer"}),
    );
}
