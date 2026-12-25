//! Talks to the built server over stdio like an MCP client: builds a small town with
//! terrain, streets, houses and trees, checks, previews and saves it. The saved map must
//! equal `tests/data/map_mcp_sample/karte.json`, which `tests/unit/test_map_mcp.gd` loads in
//! the game. `NIVO_MAP_MCP_UPDATE=1` rewrites that file.

mod client;

use client::{Client, repo, temp};
use serde_json::{Value, json};

/// Hills around a flat town core, a street grid, an avenue out of town with a bridge over
/// a side road, houses, trees, a start and a bus stop.
fn build_town(c: &mut Client) {
    let m = "testhafen";
    c.ok(
        "map_create",
        json!({"name": "Testhafen", "map": m, "size_km": 1, "seed": 7}),
    );
    let t = c.ok(
        "terrain_generate",
        json!({"map": m, "template": 3, "seed": 7, "stadt": 380, "fluss": 0, "meer": 0}),
    );
    assert!(t["max_height"].as_f64().expect("height") > 5.0, "{t}");
    let g = c.ok(
        "street_grid",
        json!({"map": m, "area": {"x0": -200, "z0": -150, "x1": 200, "z1": 150},
            "spacing": 100, "border_class": "MAIN"}),
    );
    assert_eq!(g["blocks"], json!(12), "{g}");
    // 5 x 4 crossings: 4 * 4 + 5 * 3 pieces.
    let net = c.ok("street_network", json!({"map": m}));
    assert_eq!(net["segments"].as_array().map(Vec::len), Some(31), "{g}");
    let road = c.ok(
        "street_add",
        json!({"map": m, "points": [[100, 150], [100, 330]], "name": "Hafenweg"}),
    );
    assert_eq!(road["junctions"], json!(1), "{road}");
    let bridge = c.ok(
        "street_add",
        json!({"map": m, "points": [[-60, 240], [70, 240], [130, 240], [260, 240]],
            "heights": [0, 8, 8, 0], "name": "Hochstraße"}),
    );
    assert_eq!(bridge["passes_over_or_under"], json!(1), "{bridge}");
    assert!(
        bridge["length_m"]["bridge"].as_f64().expect("m") > 60.0,
        "{bridge}"
    );
    for p in [
        [[-60, 240], [-100, 150]],
        [[260, 240], [200, 150]],
        [[100, 330], [260, 240]],
    ] {
        let r = c.ok("street_add", json!({"map": m, "points": p}));
        assert!(r["warnings"] == json!([]), "{r}");
    }
    let h = c.ok(
        "houses_along_street",
        json!({"map": m, "max": 80, "seed": 3}),
    );
    assert!(h["placed"].as_u64().expect("count") >= 40, "{h}");
    let p = c.ok(
        "plants_scatter",
        json!({"map": m, "polygon": [[-320, -300], [320, -300], [320, -180], [-320, -180]],
            "preset": "wald", "density": 0.3, "seed": 5}),
    );
    assert!(p["placed"].as_u64().expect("count") >= 50, "{p}");
    c.ok("player_start_set", json!({"map": m, "x": 0, "z": 50}));
    c.ok(
        "stop_add",
        json!({"map": m, "art": "bus", "x": 50, "z": 45}),
    );
}

#[test]
fn builds_checks_and_saves_a_town() {
    let dir = temp("town");
    let mut c = Client::start(&dir);
    let tools = c.request("tools/list", json!({}));
    let names: Vec<&str> = tools["tools"]
        .as_array()
        .expect("tools")
        .iter()
        .map(|t| t["name"].as_str().expect("name"))
        .collect();
    for n in [
        "map_list",
        "map_create",
        "street_add",
        "houses_place",
        "map_check",
        "map_preview",
    ] {
        assert!(names.contains(&n), "{n} missing in {names:?}");
    }
    build_town(&mut c);
    let chk = c.ok("map_check", json!({"map": "testhafen"}));
    assert_eq!(chk["ready"], json!(true), "{chk:#}");
    assert!(
        !dir.join("testhafen").exists(),
        "nothing on disk before map_save"
    );
    let img = c.raw("map_preview", json!({"map": "testhafen", "size": 768}));
    assert_eq!(img["content"][0]["mimeType"], json!("image/png"));
    assert!(
        img["content"][0]["data"]
            .as_str()
            .expect("png")
            .starts_with("iVBOR")
    );
    c.ok("map_save", json!({"map": "testhafen"}));
    let saved = std::fs::read_to_string(dir.join("testhafen/karte.json")).expect("saved map");
    assert!(dir.join("testhafen/vorschau.png").is_file());
    compare(&saved);
}

fn compare(saved: &str) {
    let sample = repo().join("tests/data/map_mcp_sample/karte.json");
    if std::env::var_os("NIVO_MAP_MCP_UPDATE").is_some() {
        let to = sample.parent().expect("folder");
        std::fs::create_dir_all(to).expect("folder");
        std::fs::write(&sample, saved).expect("write sample");
    }
    let want =
        std::fs::read_to_string(&sample).expect("sample map; run with NIVO_MAP_MCP_UPDATE=1");
    let (a, b): (Value, Value) = (
        serde_json::from_str(saved).expect("json"),
        serde_json::from_str(&want).expect("json"),
    );
    for k in [
        "knoten",
        "segmente",
        "gebaeude",
        "gruen",
        "spieler_start",
        "braucht",
    ] {
        assert!(near(&a[k], &b[k]), "{k} differs from the sample map");
    }
}

/// Equal up to 2 cm in numbers (the generator's floats differ a little per platform).
fn near(a: &Value, b: &Value) -> bool {
    match (a, b) {
        (Value::Number(x), Value::Number(y)) => {
            (x.as_f64().unwrap_or(0.0) - y.as_f64().unwrap_or(1.0)).abs() < 0.02
        }
        (Value::Array(x), Value::Array(y)) => {
            x.len() == y.len() && x.iter().zip(y).all(|(p, q)| near(p, q))
        }
        (Value::Object(x), Value::Object(y)) => {
            x.len() == y.len() && x.iter().all(|(k, p)| y.get(k).is_some_and(|q| near(p, q)))
        }
        _ => a == b,
    }
}

#[test]
fn undo_reopen_and_street_heights() {
    let dir = temp("heights");
    let mut c = Client::start(&dir);
    c.ok("map_create", json!({"name": "A", "map": "a"}));
    c.ok(
        "street_add",
        json!({"map": "a", "points": [[-150, 0], [150, 0]]}),
    );
    let far = c.ok(
        "street_add",
        json!({"map": "a", "points": [[0, -200], [0, -60], [0, 60], [0, 200]],
        "heights": [0, -9, -9, 0]}),
    );
    assert_eq!(far["junctions"], json!(0), "{far}");
    assert!(
        far["length_m"]["tunnel"].as_f64().expect("m") > 100.0,
        "{far}"
    );
    c.ok("map_undo", json!({"map": "a"}));
    let level = c.ok(
        "street_add",
        json!({"map": "a", "points": [[0, -200], [0, 200]]}),
    );
    assert_eq!(level["junctions"], json!(1), "{level}");
    let steep = c.err(
        "street_add",
        json!({"map": "a", "points": [[60, 90], [60, 130]], "heights": [0, 12]}),
    );
    assert!(steep.contains("too steep"), "{steep}");
    let low = c.err(
        "street_add",
        json!({"map": "a", "points": [[80, -100], [80, 100]],
        "heights": [2, 2], "bauart": "bruecke"}),
    );
    assert!(low.contains("between the streets"), "{low}");
    c.ok("map_save", json!({"map": "a"}));
    // Somebody else saves the map meanwhile: refused, then taken over on request.
    let file = dir.join("a/karte.json");
    let text = std::fs::read_to_string(&file).expect("map");
    std::fs::write(&file, format!("{text}\n")).expect("write");
    c.ok("player_start_set", json!({"map": "a", "x": 10, "z": 0}));
    assert!(
        c.err("map_save", json!({"map": "a"}))
            .contains("changed on disk")
    );
    c.ok("map_save", json!({"map": "a", "overwrite": true}));
    let mut again = Client::start(&dir);
    let net = again.ok("street_network", json!({"map": "a"}));
    assert_eq!(net["segments"].as_array().map(Vec::len), Some(4), "{net}");
}

/// A street at ground level that ends above a tunnel stays up there and joins nothing; at the
/// tunnel's open end it does join.
#[test]
fn ends_join_only_streets_on_their_level() {
    let dir = temp("levels");
    let mut c = Client::start(&dir);
    c.ok("map_create", json!({"name": "T", "map": "t"}));
    let tunnel = json!({"map": "t", "points": [[-200, 0], [-60, 0], [60, 0], [200, 0]],
        "heights": [0, -9, -9, 0]});
    c.ok("street_add", tunnel);
    let above = c.ok(
        "street_add",
        json!({"map": "t", "points": [[0, -120], [0, 1]]}),
    );
    assert_eq!(above["junctions"], json!(0), "{above}");
    c.ok("map_save", json!({"map": "t"}));
    let text = std::fs::read_to_string(dir.join("t/karte.json")).expect("map");
    let doc: Value = serde_json::from_str(&text).expect("json");
    let segs = doc["segmente"].as_array().expect("segments");
    assert_eq!(
        (segs.len(), doc["knoten"].as_array().map(Vec::len)),
        (2, Some(4))
    );
    for e in segs[1]["profil"].as_array().expect("stored heights") {
        assert!(e[1].as_f64().expect("height").abs() < 0.1, "{e}");
    }
    let on = c.ok(
        "street_add",
        json!({"map": "t", "points": [[200, 2], [200, 120]]}),
    );
    assert_eq!(on["junctions"], json!(1), "{on}");
}

#[test]
fn stays_inside_the_maps_folder() {
    let dir = temp("safety");
    let mut c = Client::start(&dir);
    for id in [
        "../evil",
        "a/b",
        "/tmp/evil",
        "..",
        "",
        "neontal/../x",
        "a\\b",
    ] {
        c.err("map_create", json!({"name": "X", "map": id}));
        c.err("map_open", json!({"map": id}));
        c.err("map_copy", json!({"source": id, "name": "X"}));
    }
    // Bundled maps can be copied, never opened for writing.
    c.err("map_open", json!({"map": "neontal"}));
    c.ok(
        "map_copy",
        json!({"source": "neontal", "name": "Kopie", "map": "kopie"}),
    );
    c.ok("map_save", json!({"map": "kopie"}));
    assert!(dir.join("kopie/karte.json").is_file());
    #[cfg(unix)]
    {
        let out = temp("outside");
        std::os::unix::fs::symlink(&out, dir.join("link")).expect("symlink");
        c.err("map_create", json!({"name": "L", "map": "link"}));
        assert_eq!(std::fs::read_dir(&out).expect("dir").count(), 0);
    }
}

/// The editor shows the player what the AI does: every tool that reaches the open map needs
/// German words there.
#[test]
fn the_editor_has_words_for_every_tool() {
    let path = concat!(
        env!("CARGO_MANIFEST_DIR"),
        "/../../src/build/live/map_live_words.gd"
    );
    let words = std::fs::read_to_string(path).expect("word list of the editor");
    let mut c = Client::start(&temp("words"));
    let tools = c.request("tools/list", json!({}));
    let files = ["catalog", "map_list", "map_create", "map_copy", "map_set"];
    for t in tools["tools"].as_array().expect("tools") {
        let name = t["name"].as_str().expect("name");
        let known = files.contains(&name) || words.contains(&format!("\"{name}\": "));
        assert!(known, "{name} is missing in map_live_words.gd");
    }
}

#[test]
fn five_km_map_takes_terrain_and_a_ring_road() {
    let dir = temp("five_km");
    let mut c = Client::start(&dir);
    let made = c.ok("map_create", json!({"name": "G", "map": "g", "size_km": 5}));
    assert_eq!(
        made["info"]["bounds"],
        json!([-2500.0, -2500.0, 2500.0, 2500.0])
    );
    let hills = c.ok(
        "terrain_generate",
        json!({"map": "g", "template": 3, "seed": 7}),
    );
    assert!(
        hills["max_height"].as_f64().expect("height") > 5.0,
        "{hills}"
    );
    c.ok(
        "street_add",
        json!({"map": "g", "points": [[-2300, 2300], [2300, 2300]]}),
    );
    c.ok("map_save", json!({"map": "g"}));
    assert!(dir.join("g/karte.json").is_file());
    c.err("map_create", json!({"name": "H", "map": "h", "size_km": 4}));
}

#[test]
fn terrain_comes_from_a_height_file_of_the_map() {
    let dir = temp("height_file");
    let mut c = Client::start(&dir);
    c.ok("map_create", json!({"name": "H", "map": "h"}));
    std::fs::create_dir_all(dir.join("h")).expect("folder");
    // West below the sea, east at 40 m.
    let rows = [-6.0_f32, 0.0, 40.0].repeat(3);
    let bytes: Vec<u8> = rows.iter().flat_map(|h| h.to_le_bytes()).collect();
    std::fs::write(dir.join("h/field.f32"), bytes).expect("file");
    let call = |file: &str, cols: i32| json!({"map": "h", "file": file, "x0": -100, "z0": -100, "step": 100, "cols": cols, "rows": 3});
    let done = c.ok("terrain_from_file", call("field.f32", 3));
    assert_eq!(done["max_height"], json!(40.0), "{done}");
    assert_eq!(done["min_height"], json!(-6.0), "{done}");
    assert!(done["sea_cells"].as_i64().expect("cells") > 100, "{done}");
    c.ok("map_save", json!({"map": "h"}));
    c.ok("map_undo", json!({"map": "h"}));
    assert!(
        c.err("terrain_from_file", call("field.f32", 4))
            .contains("expected")
    );
    c.err("terrain_from_file", call("../field.f32", 3));
    c.err("terrain_from_file", call("missing.f32", 3));
}
