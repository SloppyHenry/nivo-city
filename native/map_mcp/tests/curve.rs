//! Exact curves, tunnel portals and the budget.

mod client;

use client::{Client, temp};
use serde_json::{Value, json};

const M: &str = "k";

fn open(name: &str) -> (Client, std::path::PathBuf) {
    let dir = temp(name);
    let mut c = Client::start(&dir);
    c.ok("map_create", json!({"name": "K", "map": M}));
    (c, dir)
}

fn saved(c: &mut Client, dir: &std::path::Path) -> Value {
    c.ok("map_save", json!({"map": M}));
    let raw = std::fs::read(dir.join(M).join("karte.json")).expect("saved map");
    serde_json::from_slice(&raw).expect("JSON")
}

#[test]
fn corner_and_continuation_keep_their_alignment() {
    let (mut c, dir) = open("curve_exact");
    let r = c.ok(
        "street_curve",
        json!({"map": M, "from": [-200, 0], "corner": [0, 0], "to": [0, 200], "max_radius": 80, "class": "COLLECTOR"}),
    );
    assert_eq!(r["exact"], true, "{r}");
    assert_eq!(r["radius_m"], 80.0, "{r}");
    // The street ends heading +z; the next arc bends on without a kink.
    let r = c.ok(
        "street_curve",
        json!({"map": M, "from": [1, 199], "to": [100, 300], "class": "COLLECTOR"}),
    );
    assert_eq!(r["exact"], true, "{r}");
    let doc = saved(&mut c, &dir);
    let segs = doc["segmente"].as_array().expect("segments");
    assert_eq!(segs.len(), 2);
    let h = segs[1]["trasse"]["h"].as_f64().expect("heading");
    assert!((h - std::f64::consts::FRAC_PI_2).abs() < 1e-3, "{h}");
    assert_eq!(segs[0]["b"], segs[1]["a"]);
    assert!(
        doc["braucht"]
            .as_array()
            .expect("features")
            .contains(&json!("trasse"))
    );
}

#[test]
fn bad_curves_are_refused_and_change_nothing() {
    let (mut c, _dir) = open("curve_bad");
    let e = c.err(
        "street_curve",
        json!({"map": M, "from": [-10, 0], "corner": [0, 0], "to": [0, 10], "class": "MAIN"}),
    );
    assert!(e.contains("too tight"), "{e}");
    let e = c.err(
        "street_curve",
        json!({"map": M, "from": [0, 0], "to": [100, 50]}),
    );
    assert!(e.contains("open end"), "{e}");
    let o = c.ok("map_overview", json!({"map": M}));
    assert_eq!(o["counts"]["segments"], 0, "{o}");
}

#[test]
fn a_curve_across_a_street_gets_a_junction() {
    let (mut c, _dir) = open("curve_cross");
    c.ok(
        "street_add",
        json!({"map": M, "points": [[-100, -100], [-100, 100]], "class": "GRID"}),
    );
    let r = c.ok(
        "street_curve",
        json!({"map": M, "from": [-200, 0], "corner": [0, 0], "to": [0, 200], "max_radius": 60}),
    );
    assert_eq!(r["junctions"], 1, "{r}");
    assert_eq!(r["exact"], false, "{r}");
}

#[test]
fn portals_and_budget() {
    let (mut c, dir) = open("curve_portal");
    c.ok(
        "street_add",
        json!({"map": M, "points": [[-300, 0], [300, 0]], "bauart": "tunnel", "class": "GRID"}),
    );
    c.ok(
        "street_change",
        json!({"map": M, "x": 0, "z": 0, "portal": "naturstein"}),
    );
    let doc = saved(&mut c, &dir);
    assert_eq!(doc["segmente"][0]["portal_stil"], "naturstein");
    assert_eq!(doc["segmente"][0]["bauart"], "tunnel");
    c.ok(
        "street_change",
        json!({"map": M, "x": 0, "z": 0, "portal": "auto"}),
    );
    assert!(
        saved(&mut c, &dir)["segmente"][0]
            .get("portal_stil")
            .is_none()
    );
    c.err(
        "street_change",
        json!({"map": M, "x": 0, "z": 0, "portal": "holz"}),
    );
    let b = c.ok("map_overview", json!({"map": M}))["budget"].clone();
    assert_eq!(b["lights"]["used"], 20.0, "{b}");
    assert_eq!(b["state"], "ok", "{b}");
}
