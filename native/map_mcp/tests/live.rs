//! The map `@editor`: a small stand-in for the game's editor answers on 127.0.0.1 like
//! `MapLiveDesk`; the real one is tested by `tests/unit/test_map_live.gd`.

mod client;

use client::{Client, temp};
use serde_json::{Value, json};
use std::io::{BufRead, BufReader, Write};
use std::net::TcpListener;
use std::path::Path;
use std::sync::{Arc, Mutex};

#[derive(Default)]
struct Editor {
    doc: Value,
    revision: i64,
    applied: Vec<Value>,
    refuse: Vec<&'static str>,
    asked: Vec<Value>,
}

fn answer(e: &mut Editor, rq: &Value) -> Value {
    let ok = |e: &Editor| json!({"ok": true, "revision": e.revision, "name": "Offen", "id": ""});
    match rq["op"].as_str().expect("op") {
        "info" => ok(e),
        "get" => {
            let mut v = ok(e);
            v["doc"] = e.doc.clone();
            v
        }
        "hello" => json!({"ok": true}),
        "apply" if !e.refuse.is_empty() => json!({"ok": false, "error": e.refuse.remove(0)}),
        "apply" if rq["revision"] != json!(e.revision) => json!({"ok": false, "error": "changed"}),
        "apply" => {
            for (k, v) in rq["changes"].as_object().expect("changes") {
                e.doc[k] = v.clone();
            }
            e.applied.push(rq["changes"].clone());
            e.asked.push(rq.clone());
            e.revision += 1;
            ok(e)
        }
        "save" => json!({"ok": false, "error": "unnamed"}),
        op => panic!("unexpected {op}"),
    }
}

fn start_editor(file: &Path, doc: Value) -> Arc<Mutex<Editor>> {
    let e = Arc::new(Mutex::new(Editor {
        doc,
        revision: 1,
        ..Default::default()
    }));
    let srv = TcpListener::bind("127.0.0.1:0").expect("port");
    let port = srv.local_addr().expect("address").port();
    std::fs::write(file, json!({"port": port, "token": "abc"}).to_string()).expect("file");
    let shared = e.clone();
    std::thread::spawn(move || {
        for s in srv.incoming() {
            let mut s = s.expect("connection");
            let mut line = String::new();
            BufReader::new(&s).read_line(&mut line).expect("request");
            let rq: Value = serde_json::from_str(&line).expect("json");
            assert_eq!(rq["token"], json!("abc"));
            let v = answer(&mut shared.lock().expect("lock"), &rq);
            writeln!(s, "{v}").expect("answer");
        }
    });
    e
}

#[test]
fn changes_go_to_the_open_editor() {
    let root = temp("live");
    let dir = root.join("karten");
    std::fs::create_dir_all(&dir).expect("folder");
    let mut c = Client::start(&dir);
    let off = c.err("map_open", json!({"map": "@editor"}));
    assert!(off.contains("KI-Verbindung"), "{off}");
    c.ok("map_create", json!({"name": "V", "map": "v"}));
    c.ok("map_save", json!({"map": "v"}));
    let text = std::fs::read_to_string(dir.join("v/karte.json")).expect("map");
    let doc = serde_json::from_str(&text).expect("json");
    let editor = start_editor(&root.join("map_live.json"), doc);
    assert_eq!(
        c.ok("map_list", json!({}))["editor"]["map"],
        json!("@editor")
    );

    editor.lock().expect("lock").refuse = vec!["busy", "paused", "busy"];
    let road = json!({"map": "@editor", "points": [[-150, 0], [150, 0]]});
    c.ok("street_add", road);
    {
        let e = editor.lock().expect("lock");
        let keys: Vec<&String> = e.applied[0].as_object().expect("object").keys().collect();
        assert_eq!(keys, ["knoten", "segmente"], "only what changed is sent");
        assert_eq!(e.asked[0]["tool"], "street_add");
        assert_eq!(e.asked[0]["at"], json!([0.0, 0.0]));
    }
    editor.lock().expect("lock").refuse = vec!["stopped"];
    let road = json!({"map": "@editor", "points": [[0, 40], [150, 40]]});
    let stopped = c.err("street_add", road);
    assert!(stopped.contains("stopped the building"), "{stopped}");
    // The player builds meanwhile: the next call sees it.
    {
        let mut e = editor.lock().expect("lock");
        e.doc["segmente"] = json!([]);
        e.doc["knoten"] = json!([]);
        e.revision += 1;
    }
    let net = c.ok("street_network", json!({"map": "@editor"}));
    assert_eq!(net["segments"], json!([]));
    assert!(
        c.err("map_save", json!({"map": "@editor"}))
            .contains("Speichern unter")
    );
    c.err("map_set", json!({"map": "@editor", "seed": 3}));
    assert!(!dir.join("@editor").exists());
}
