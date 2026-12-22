//! Open maps of one server run: loaded on first use, edited in memory with undo/redo,
//! written only by `map_save` (atomic, plus a small `vorschau.png` for the game's map list).
//! The map `@editor` lives in the game's editor instead: read before every call, every change
//! goes straight there and becomes a step of the editor's own undo history.

use crate::live::{self, EDITOR, Live};
use crate::map::Map;
use crate::preview;
use crate::store::{self, Config};
use crate::terrain::Terrain;
use serde_json::{Map as JMap, Value, json};
use std::collections::HashMap;

const UNDO_STEPS: usize = 20;

type Snapshot = (JMap<String, Value>, Option<Terrain>);

pub struct Open {
    pub map: Map,
    pub dirty: bool,
    /// Fingerprint of the file when it was read or written here; None = no file yet.
    disk: Option<u64>,
    undo: Vec<Snapshot>,
    redo: Vec<Snapshot>,
    /// Revision of the editor's map this copy belongs to (`@editor` only).
    revision: Value,
}

pub struct Session {
    pub cfg: Config,
    pub live: Live,
    pub open: HashMap<String, Open>,
}

impl Session {
    pub fn new(cfg: Config) -> Session {
        let dir = cfg.maps_dir.parent().unwrap_or(&cfg.maps_dir);
        Session {
            live: Live {
                file: dir.join(live::FILE),
            },
            cfg,
            open: HashMap::new(),
        }
    }

    /// Opens player map `id` (loads it from disk on first use).
    pub fn get(&mut self, id: &str) -> Result<&mut Open, String> {
        if id == EDITOR {
            self.sync()?;
        }
        if !self.open.contains_key(id) {
            let dir = self.cfg.user_dir(id)?;
            if !dir.join(store::FILE).is_file() {
                let hint = if self.cfg.bundled_dir(id).is_some() {
                    " (bundled maps are read-only: use map_copy first)"
                } else {
                    ""
                };
                return Err(format!("no map {id:?} in the maps folder{hint}"));
            }
            let map = Map::from_value(store::read_map(&dir)?)?;
            self.insert(id, map, false);
        }
        Ok(self.open.get_mut(id).expect("open map"))
    }

    /// Brings the copy of the editor's map up to date.
    fn sync(&mut self) -> Result<(), String> {
        let rev = self.live.ask("info", json!({}))?["revision"].take();
        if self.open.get(EDITOR).is_some_and(|o| o.revision == rev) {
            return Ok(());
        }
        let mut v = self.live.ask("get", json!({}))?;
        let map = Map::from_value(v["doc"].take())?;
        self.insert(EDITOR, map, false);
        self.open.get_mut(EDITOR).expect("open map").revision = v["revision"].take();
        Ok(())
    }

    /// Runs `f` on a copy of the editor's map and hands the difference to the editor.
    fn edit_live<T>(&mut self, f: impl FnOnce(&mut Map) -> Result<T, String>) -> Result<T, String> {
        self.sync()?;
        let o = self.open.get_mut(EDITOR).expect("open map");
        let old = o.map.to_value();
        let done = f(&mut o.map);
        let changes = live::changes(&old, &o.map.to_value());
        let sent = match &done {
            Ok(_) if changes.is_empty() => Ok(o.revision.clone()),
            Ok(_) => self
                .live
                .ask("apply", json!({"revision": o.revision, "changes": changes}))
                .map(|mut v| v["revision"].take()),
            Err(e) => Err(e.clone()),
        };
        match sent {
            Ok(rev) => {
                o.revision = rev;
                done
            }
            Err(e) => {
                self.open.remove(EDITOR);
                Err(e)
            }
        }
    }

    pub fn insert(&mut self, id: &str, map: Map, dirty: bool) {
        let disk = self.fingerprint(id);
        self.open.insert(
            id.to_string(),
            Open {
                map,
                dirty,
                disk,
                undo: Vec::new(),
                redo: Vec::new(),
                revision: Value::Null,
            },
        );
    }

    fn fingerprint(&self, id: &str) -> Option<u64> {
        use std::hash::{DefaultHasher, Hasher};
        let dir = self.cfg.user_dir(id).ok()?;
        let mut h = DefaultHasher::new();
        h.write(&std::fs::read(dir.join(store::FILE)).ok()?);
        Some(h.finish())
    }

    /// Applies `f` as one undo step; on error the map stays unchanged.
    pub fn edit<T>(
        &mut self,
        id: &str,
        f: impl FnOnce(&mut Map) -> Result<T, String>,
    ) -> Result<T, String> {
        if id == EDITOR {
            return self.edit_live(f);
        }
        let o = self.get(id)?;
        let snap: Snapshot = (o.map.doc.clone(), o.map.terrain.clone());
        match f(&mut o.map) {
            Ok(v) => {
                o.undo.push(snap);
                if o.undo.len() > UNDO_STEPS {
                    o.undo.remove(0);
                }
                o.redo.clear();
                o.dirty = true;
                Ok(v)
            }
            Err(e) => {
                (o.map.doc, o.map.terrain) = snap;
                Err(e)
            }
        }
    }

    /// One step back or forward; the number of steps left (None: the editor keeps them).
    pub fn undo(&mut self, id: &str, redo: bool) -> Result<Option<usize>, String> {
        if id == EDITOR {
            let op = if redo { "redo" } else { "undo" };
            return self.live.ask(op, json!({})).map(|_| None);
        }
        let o = self.get(id)?;
        let (from, to) = if redo {
            (&mut o.redo, &mut o.undo)
        } else {
            (&mut o.undo, &mut o.redo)
        };
        let Some(s) = from.pop() else {
            return Err(if redo {
                "nothing to redo"
            } else {
                "nothing to undo"
            }
            .into());
        };
        to.push((o.map.doc.clone(), o.map.terrain.clone()));
        (o.map.doc, o.map.terrain) = s;
        o.dirty = true;
        Ok(Some(from.len()))
    }

    /// Writes `karte.json` and `vorschau.png` of open map `id`. Refuses if somebody else (the
    /// game's editor) changed the file since it was opened, unless `overwrite`.
    pub fn save(&mut self, id: &str, overwrite: bool) -> Result<String, String> {
        if id == EDITOR {
            let v = self.live.ask("save", json!({}))?;
            return Ok(format!(
                "{} (saved by the editor)",
                v["id"].as_str().unwrap_or("")
            ));
        }
        let known = self.get(id)?.disk;
        if !overwrite && self.fingerprint(id) != known {
            return Err("the map file changed on disk since it was opened here (saved in the game?); \
                map_open with discard=true takes that version, map_save with overwrite=true replaces it"
                .into());
        }
        let text = {
            let o = self.get(id)?;
            to_text(&o.map.to_value())?
        };
        let path = self.cfg.write(id, store::FILE, text.as_bytes())?;
        let o = self.open.get_mut(id).expect("open map");
        let img = preview::render(&o.map, preview::default_box(&o.map), 256, None);
        self.cfg.write(id, store::PREVIEW, &img.png())?;
        let disk = self.fingerprint(id);
        let o = self.open.get_mut(id).expect("open map");
        (o.dirty, o.disk) = (false, disk);
        Ok(path.display().to_string())
    }
}

/// JSON text like the game writes it (tab indent, keys in order).
pub fn to_text(v: &Value) -> Result<String, String> {
    use serde::Serialize;
    let mut buf = Vec::new();
    let fmt = serde_json::ser::PrettyFormatter::with_indent(b"\t");
    let mut ser = serde_json::Serializer::with_formatter(&mut buf, fmt);
    v.serialize(&mut ser).map_err(|e| e.to_string())?;
    let text = String::from_utf8(buf).map_err(|e| e.to_string())?;
    if text.len() as u64 > store::MAX_BYTES {
        return Err("map too large (over 16 MiB), not saved".into());
    }
    Ok(text)
}
