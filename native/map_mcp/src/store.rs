//! Map folders on disk, with the same safety rules as `MapStore`/`MapLibrary` in the game:
//! names `[a-zA-Z0-9_-]{1,40}` only (no path escape), writes only below the maps folder,
//! bundled maps are read-only, files at most 16 MiB, atomic writes (`.tmp` then rename).

use serde_json::Value;
use std::fs;
use std::path::{Path, PathBuf};

pub const FILE: &str = "karte.json";
pub const PREVIEW: &str = "vorschau.png";
pub const MAX_BYTES: u64 = 16 * 1024 * 1024;
const MAX_DEPTH: usize = 200;

pub struct Config {
    /// Player maps (`user://karten` of the game).
    pub maps_dir: PathBuf,
    /// Game checkout or install, for the bundled maps (`resources/karten`); optional.
    pub game_dir: Option<PathBuf>,
}

impl Config {
    pub fn from_args(args: impl Iterator<Item = String>) -> Result<Config, String> {
        let mut maps = std::env::var_os("NIVO_MAPS_DIR").map(PathBuf::from);
        let mut game = std::env::var_os("NIVO_GAME_DIR").map(PathBuf::from);
        let mut it = args;
        while let Some(a) = it.next() {
            match a.as_str() {
                "--maps-dir" => maps = it.next().map(PathBuf::from),
                "--game-dir" => game = it.next().map(PathBuf::from),
                "--help" | "-h" => {
                    return Err("usage: nivo-map-mcp [--maps-dir <dir>] [--game-dir <dir>]".into());
                }
                other => return Err(format!("unknown argument {other}")),
            }
        }
        let maps_dir = maps
            .or_else(default_maps_dir)
            .ok_or("no maps folder (--maps-dir)")?;
        Ok(Config {
            maps_dir,
            game_dir: game,
        })
    }

    /// Folder of player map `name`; error for an invalid name.
    pub fn user_dir(&self, name: &str) -> Result<PathBuf, String> {
        if !valid_name(name) {
            return Err(format!(
                "invalid map id {name:?}: 1-40 characters of a-z, A-Z, 0-9, _ and -"
            ));
        }
        Ok(self.maps_dir.join(name))
    }

    /// Folder of bundled map `name` (read-only), if a game folder is known.
    pub fn bundled_dir(&self, name: &str) -> Option<PathBuf> {
        if !valid_name(name) {
            return None;
        }
        let d = self.game_dir.as_ref()?.join("resources/karten").join(name);
        d.join(FILE).is_file().then_some(d)
    }

    pub fn bundled(&self) -> Vec<String> {
        let Some(g) = &self.game_dir else {
            return Vec::new();
        };
        folders(&g.join("resources/karten"))
            .into_iter()
            .filter(|n| self.bundled_dir(n).is_some())
            .collect()
    }

    pub fn user_maps(&self) -> Vec<String> {
        folders(&self.maps_dir)
    }

    /// Writes `bytes` to `<maps_dir>/<name>/<file>` atomically. Refuses anything that would
    /// end up outside the maps folder (symlinks included) or inside the bundled maps.
    pub fn write(&self, name: &str, file: &str, bytes: &[u8]) -> Result<PathBuf, String> {
        if bytes.len() as u64 > MAX_BYTES {
            return Err("map too large (over 16 MiB), not saved".into());
        }
        if !matches!(file, FILE | PREVIEW) {
            return Err(format!("not a map file: {file}"));
        }
        let dir = self.user_dir(name)?;
        fs::create_dir_all(&dir).map_err(|e| format!("cannot create {}: {e}", dir.display()))?;
        let root = canon(&self.maps_dir)?;
        let real = canon(&dir)?;
        if !real.starts_with(&root) || real == root {
            return Err("map folder lies outside the maps folder".into());
        }
        if let Some(g) = &self.game_dir
            && let Ok(res) = canon(&g.join("resources/karten"))
            && real.starts_with(res)
        {
            return Err("bundled maps are never overwritten".into());
        }
        let target = real.join(file);
        if target.is_symlink() {
            return Err("refusing to write through a symlink".into());
        }
        let tmp = real.join(format!("{file}.tmp"));
        fs::write(&tmp, bytes).map_err(|e| format!("write failed: {e}"))?;
        fs::rename(&tmp, &target).map_err(|e| {
            let _ = fs::remove_file(&tmp);
            format!("rename failed: {e}")
        })?;
        Ok(target)
    }
}

fn canon(p: &Path) -> Result<PathBuf, String> {
    fs::canonicalize(p).map_err(|e| format!("{}: {e}", p.display()))
}

fn folders(dir: &Path) -> Vec<String> {
    let mut out: Vec<String> = fs::read_dir(dir)
        .map(|rd| {
            rd.filter_map(Result::ok)
                .filter(|e| e.path().is_dir())
                .filter_map(|e| e.file_name().into_string().ok())
                .filter(|n| valid_name(n))
                .collect()
        })
        .unwrap_or_default();
    out.sort();
    out
}

/// Default `user://karten` of the game ("Nivo City", no custom user dir).
fn default_maps_dir() -> Option<PathBuf> {
    let home = std::env::var_os("HOME").map(PathBuf::from);
    let base = if cfg!(target_os = "macos") {
        home?.join("Library/Application Support/Godot/app_userdata")
    } else if cfg!(windows) {
        PathBuf::from(std::env::var_os("APPDATA")?).join("Godot/app_userdata")
    } else {
        match std::env::var_os("XDG_DATA_HOME") {
            Some(x) => PathBuf::from(x).join("godot/app_userdata"),
            None => home?.join(".local/share/godot/app_userdata"),
        }
    };
    Some(base.join("Nivo City/karten"))
}

/// `MapStore.NAME_PATTERN`: `^[a-zA-Z0-9_-]{1,40}$`.
pub fn valid_name(name: &str) -> bool {
    (1..=40).contains(&name.len())
        && name
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
}

/// Free map id from a display name (umlauts resolved), like `MapLibrary.make_id`.
pub fn make_id(cfg: &Config, display: &str) -> String {
    let s = display
        .to_lowercase()
        .replace('ä', "ae")
        .replace('ö', "oe")
        .replace('ü', "ue")
        .replace('ß', "ss");
    let mut base = String::new();
    let mut gap = false;
    for ch in s.chars() {
        if ch.is_ascii_alphanumeric() || ch == '_' || ch == '-' {
            base.push(ch);
            gap = false;
        } else if !gap && !base.is_empty() {
            base.push('_');
            gap = true;
        }
    }
    let mut base: String = base.trim_matches('_').chars().take(36).collect();
    if base.is_empty() {
        base = "karte".into();
    }
    let mut cand = base.clone();
    let mut n = 2;
    while cfg.maps_dir.join(&cand).exists() {
        cand = format!("{base}_{n}");
        n += 1;
    }
    cand
}

/// Reads `<dir>/karte.json` with the game's guards (size, nesting, JSON object).
pub fn read_map(dir: &Path) -> Result<Value, String> {
    let path = dir.join(FILE);
    let meta = fs::metadata(&path).map_err(|_| format!("file missing: {}", path.display()))?;
    if meta.len() > MAX_BYTES {
        return Err("file too large (over 16 MiB)".into());
    }
    let text = fs::read_to_string(&path).map_err(|e| format!("not readable: {e}"))?;
    if too_deep(&text) {
        return Err("nesting too deep".into());
    }
    let v: Value = serde_json::from_str(&text).map_err(|e| format!("not JSON: {e}"))?;
    if !v.is_object() {
        return Err("not a JSON object".into());
    }
    Ok(v)
}

fn too_deep(text: &str) -> bool {
    let mut depth = 0usize;
    for b in text.bytes() {
        match b {
            b'[' | b'{' => {
                depth += 1;
                if depth > MAX_DEPTH {
                    return true;
                }
            }
            b']' | b'}' => depth = depth.saturating_sub(1),
            _ => {}
        }
    }
    false
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names_reject_escapes() {
        assert!(valid_name("my_map-2"));
        for bad in ["", "../x", "a/b", "a.b", "a b", &"x".repeat(41)] {
            assert!(!valid_name(bad), "{bad}");
        }
    }

    #[test]
    fn writes_stay_inside() {
        let root = std::env::temp_dir().join(format!("nivo_mcp_store_{}", std::process::id()));
        let cfg = Config {
            maps_dir: root.clone(),
            game_dir: None,
        };
        fs::create_dir_all(&root).unwrap();
        assert!(cfg.write("ok", FILE, b"{}").is_ok());
        assert!(cfg.write("../evil", FILE, b"{}").is_err());
        assert!(cfg.write("ok", "other.txt", b"x").is_err());
        assert_eq!(make_id(&cfg, "Ök Stadt!"), "oek_stadt");
        assert_eq!(make_id(&cfg, "ok"), "ok_2");
        let _ = fs::remove_dir_all(root);
    }
}
