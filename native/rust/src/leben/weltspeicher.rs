//! World state of a multiplayer server in SQLite (`welt.sqlite`).
//!
//! The state is kept as rows: one per player (`spieler`) and one per top-level part
//! (`teil`: karte, uhr, markt, version). A write only touches rows whose JSON changed, in
//! one transaction, so a small change no longer rewrites the whole world.

use rusqlite::{Connection, params};
use serde_json::{Map, Value};

const SCHEMA: &str = "
PRAGMA journal_mode = WAL;
PRAGMA synchronous = NORMAL;
CREATE TABLE IF NOT EXISTS teil (name TEXT PRIMARY KEY, json TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS spieler (id TEXT PRIMARY KEY, json TEXT NOT NULL);
";

fn open(path: &str) -> rusqlite::Result<Connection> {
    let conn = Connection::open(path)?;
    conn.execute_batch(SCHEMA)?;
    Ok(conn)
}

/// Writes `state` (the object `WorldStore.capture` builds); players missing from it are
/// deleted. Returns false on any error, leaving the old state intact.
pub fn schreiben(path: &str, state: &Value) -> bool {
    let Some(obj) = state.as_object() else {
        return false;
    };
    write_rows(path, obj).is_ok()
}

fn write_rows(path: &str, obj: &Map<String, Value>) -> rusqlite::Result<()> {
    let mut conn = open(path)?;
    let tx = conn.transaction()?;
    {
        let mut teil = tx.prepare_cached(
            "INSERT INTO teil (name, json) VALUES (?1, ?2) ON CONFLICT(name) \
             DO UPDATE SET json = excluded.json WHERE json != excluded.json",
        )?;
        for (name, value) in obj.iter().filter(|(k, _)| *k != "spieler") {
            teil.execute(params![name, value.to_string()])?;
        }
        let mut spieler = tx.prepare_cached(
            "INSERT INTO spieler (id, json) VALUES (?1, ?2) ON CONFLICT(id) \
             DO UPDATE SET json = excluded.json WHERE json != excluded.json",
        )?;
        let players = obj.get("spieler").and_then(Value::as_object);
        tx.execute(
            "CREATE TEMP TABLE IF NOT EXISTS da (id TEXT PRIMARY KEY)",
            [],
        )?;
        tx.execute("DELETE FROM da", [])?;
        let mut da = tx.prepare_cached("INSERT OR IGNORE INTO da (id) VALUES (?1)")?;
        for (id, value) in players.into_iter().flatten() {
            spieler.execute(params![id, value.to_string()])?;
            da.execute(params![id])?;
        }
        tx.execute(
            "DELETE FROM spieler WHERE id NOT IN (SELECT id FROM da)",
            [],
        )?;
    }
    tx.commit()
}

/// The stored state as one object; `Null` if there is none or it can't be read.
pub fn lesen(path: &str) -> Value {
    if !std::path::Path::new(path).exists() {
        return Value::Null;
    }
    read_rows(path).unwrap_or(Value::Null)
}

fn read_rows(path: &str) -> rusqlite::Result<Value> {
    let conn = open(path)?;
    let mut out = Map::new();
    let mut teil = conn.prepare("SELECT name, json FROM teil")?;
    for row in teil.query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?)))? {
        let (name, json) = row?;
        out.insert(name, serde_json::from_str(&json).unwrap_or(Value::Null));
    }
    let mut players = Map::new();
    let mut spieler = conn.prepare("SELECT id, json FROM spieler")?;
    for row in spieler.query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?)))? {
        let (id, json) = row?;
        if let Ok(v) = serde_json::from_str(&json) {
            players.insert(id, v);
        }
    }
    if out.is_empty() && players.is_empty() {
        return Ok(Value::Null);
    }
    out.insert("spieler".into(), Value::Object(players));
    Ok(Value::Object(out))
}

/// Godot binding: `WorldStoreNative.write(path, json)` / `read(path)` ("" if none).
#[derive(godot::prelude::GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct WorldStoreNative;

#[godot::prelude::godot_api]
impl WorldStoreNative {
    #[func]
    fn write(path: godot::prelude::GString, raw: godot::prelude::GString) -> bool {
        match serde_json::from_str(&raw.to_string()) {
            Ok(v) => schreiben(&path.to_string(), &v),
            Err(_) => false,
        }
    }

    #[func]
    fn read(path: godot::prelude::GString) -> godot::prelude::GString {
        match lesen(&path.to_string()) {
            Value::Null => godot::prelude::GString::new(),
            v => godot::prelude::GString::from(&v.to_string()),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn tmp(name: &str) -> String {
        let p = std::env::temp_dir().join(format!(
            "nivo_weltspeicher_{name}_{}.sqlite",
            std::process::id()
        ));
        let _ = std::fs::remove_file(&p);
        p.to_string_lossy().into_owned()
    }

    #[test]
    fn round_trip_and_delete() {
        let p = tmp("rt");
        assert_eq!(lesen(&p), Value::Null);
        let a =
            json!({"version": 1, "uhr": {"t": 5}, "spieler": {"a": {"geld": 3}, "b": {"geld": 4}}});
        assert!(schreiben(&p, &a));
        assert_eq!(lesen(&p), a);
        let b = json!({"version": 1, "uhr": {"t": 6}, "spieler": {"a": {"geld": 9}}});
        assert!(schreiben(&p, &b));
        assert_eq!(lesen(&p), b);
        assert!(!schreiben(&p, &json!([1])));
        assert_eq!(lesen(&p), b);
        let _ = std::fs::remove_file(&p);
    }
}
