//! Live connection to the map that is open in the game's editor (`src/build/live`): one line
//! of JSON per request over 127.0.0.1. The editor writes port and token to `map_live.json`
//! next to the maps folder while the connection is switched on.

use serde_json::{Map as JMap, Value, json};
use std::io::{BufRead, BufReader, Read, Write};
use std::net::{Ipv4Addr, SocketAddr, TcpStream};
use std::path::PathBuf;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

/// Map id of the map open in the editor (never a valid folder name).
pub const EDITOR: &str = "@editor";
pub const FILE: &str = "map_live.json";
/// How long to wait while the editor is working (terrain, block filling, mouse held).
const BUSY: Duration = Duration::from_secs(30);
/// How long to wait while the player has paused the AI.
const PAUSED: Duration = Duration::from_secs(40);
const ANSWER: Duration = Duration::from_secs(90);
const MAX_ANSWER: u64 = 64 * 1024 * 1024;

/// How often the server tells the editor that an AI client is there.
const BEAT: Duration = Duration::from_secs(4);

#[derive(Clone)]
pub struct Live {
    /// `map_live.json`.
    pub file: PathBuf,
    /// Tool that is running; the editor shows it to the player.
    pub tool: String,
    /// Where it works (centre of its points, if it has any); the editor's camera goes there.
    pub at: Option<[f64; 2]>,
    /// Name of the AI client from `initialize`.
    pub client: Arc<Mutex<String>>,
}

impl Live {
    pub fn new(file: PathBuf) -> Live {
        Live {
            file,
            tool: String::new(),
            at: None,
            client: Arc::default(),
        }
    }

    /// Notes which tool runs with which arguments.
    pub fn begin(&mut self, tool: &str, args: &Value) {
        self.tool = tool.to_string();
        self.at = place(args);
    }

    /// Says hello while this server runs, so the editor shows "connected" between two calls.
    pub fn beat(&self) {
        let live = Live::new(self.file.clone());
        let live = Live {
            client: self.client.clone(),
            ..live
        };
        std::thread::spawn(move || {
            loop {
                std::thread::sleep(BEAT);
                let _ = live.once("hello", &json!({}));
            }
        });
    }

    /// Sends `op` with `extra` fields; the answer object. `busy` is retried for a while.
    pub fn ask(&self, op: &str, extra: Value) -> Result<Value, String> {
        let start = Instant::now();
        loop {
            let v = self.once(op, &extra)?;
            if v["ok"] == json!(true) {
                return Ok(v);
            }
            match v["error"].as_str().unwrap_or("no reason given") {
                "paused" if start.elapsed() < PAUSED => {
                    std::thread::sleep(Duration::from_millis(400));
                }
                "busy" if start.elapsed() < BUSY => {
                    std::thread::sleep(Duration::from_millis(200));
                }
                e => return Err(explain(e)),
            }
        }
    }

    fn once(&self, op: &str, extra: &Value) -> Result<Value, String> {
        let off = "no live connection: in the game's map editor switch on 'Karte' > \
            'KI-Verbindung' first";
        let text = std::fs::read_to_string(&self.file).map_err(|_| off.to_string())?;
        let info: Value = serde_json::from_str(&text).map_err(|_| off.to_string())?;
        let port = info["port"]
            .as_u64()
            .and_then(|p| u16::try_from(p).ok())
            .ok_or(off)?;
        let at = SocketAddr::from((Ipv4Addr::LOCALHOST, port));
        let mut s =
            TcpStream::connect_timeout(&at, Duration::from_secs(3)).map_err(|_| off.to_string())?;
        let lost = |e: std::io::Error| format!("the editor did not answer ({e})");
        s.set_read_timeout(Some(ANSWER)).map_err(lost)?;
        s.set_write_timeout(Some(ANSWER)).map_err(lost)?;
        let mut rq = extra.as_object().cloned().unwrap_or_default();
        rq.insert("token".into(), info["token"].clone());
        rq.insert("op".into(), json!(op));
        rq.insert("tool".into(), json!(self.tool));
        rq.insert("at".into(), json!(self.at));
        if let Ok(c) = self.client.lock() {
            rq.insert("client".into(), json!(*c));
        }
        s.write_all(format!("{}\n", Value::Object(rq)).as_bytes())
            .map_err(lost)?;
        let mut line = String::new();
        BufReader::new(s.take(MAX_ANSWER))
            .read_line(&mut line)
            .map_err(lost)?;
        serde_json::from_str(&line).map_err(|_| "the editor closed the connection".to_string())
    }
}

/// Centre of the place a tool call names: a point, an area, a list of points or of things.
fn place(a: &Value) -> Option<[f64; 2]> {
    let xz = |v: &Value| -> Option<[f64; 2]> {
        match v {
            Value::Array(p) => Some([p.first()?.as_f64()?, p.get(1)?.as_f64()?]),
            _ => Some([v.get("x")?.as_f64()?, v.get("z")?.as_f64()?]),
        }
    };
    let goal = |v: &Value| Some([v.get("to_x")?.as_f64()?, v.get("to_z")?.as_f64()?]);
    if let Some(p) = goal(a).or_else(|| xz(a)) {
        return Some(p);
    }
    if let Some(b) = a.get("area") {
        let n = |k: &str| b.get(k).and_then(Value::as_f64);
        return Some([(n("x0")? + n("x1")?) / 2.0, (n("z0")? + n("z1")?) / 2.0]);
    }
    let list = ["points", "polygon", "items"]
        .iter()
        .find_map(|k| a.get(*k)?.as_array())?;
    let all: Vec<[f64; 2]> = list.iter().filter_map(xz).collect();
    let sum = all
        .iter()
        .fold([0.0, 0.0], |s, p| [s[0] + p[0], s[1] + p[1]]);
    let n = all.len() as f64;
    (n > 0.0).then(|| [sum[0] / n, sum[1] / n])
}

fn explain(e: &str) -> String {
    match e {
        "busy" => "the editor is still working on the last change; try again".into(),
        "playing" => "the game is in play mode; go back to the editor (B) first".into(),
        "paused" => "the player has paused the building; nothing was changed. Wait and try the same call again, or ask the player".into(),
        "stopped" => "the player has stopped the building; nothing was changed. Do not go on until the player allows it again in the editor".into(),
        "changed" => "the player changed the map in the editor just now; look again and retry".into(),
        "unnamed" => "this map has no player map file yet; the player has to use 'Speichern unter' in the editor once".into(),
        e => format!("the editor refused: {e}"),
    }
}

/// Top-level keys of `karte.json` that differ; removed keys are null.
pub fn changes(old: &Value, new: &Value) -> JMap<String, Value> {
    let none = JMap::new();
    let (a, b) = (
        old.as_object().unwrap_or(&none),
        new.as_object().unwrap_or(&none),
    );
    let derived = |k: &str| matches!(k, "version" | "braucht");
    let mut out: JMap<String, Value> = b
        .iter()
        .filter(|(k, v)| !derived(k) && a.get(*k) != Some(*v))
        .map(|(k, v)| (k.clone(), v.clone()))
        .collect();
    for k in a.keys().filter(|k| !derived(k) && !b.contains_key(*k)) {
        out.insert(k.clone(), Value::Null);
    }
    out
}
