//! MCP client for the tests: starts the built server and talks to it over stdio.

use serde_json::{Value, json};
use std::io::{BufRead, BufReader, Write};
use std::path::{Path, PathBuf};
use std::process::{Child, ChildStdin, ChildStdout, Command, Stdio};

pub struct Client {
    child: Child,
    to: ChildStdin,
    from: BufReader<ChildStdout>,
    next: i64,
}

impl Client {
    pub fn start(maps: &Path) -> Client {
        let mut child = Command::new(env!("CARGO_BIN_EXE_nivo-map-mcp"))
            .arg("--maps-dir")
            .arg(maps)
            .arg("--game-dir")
            .arg(repo())
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()
            .expect("server starts");
        let to = child.stdin.take().expect("stdin");
        let from = BufReader::new(child.stdout.take().expect("stdout"));
        let mut c = Client {
            child,
            to,
            from,
            next: 1,
        };
        let init = c.request(
            "initialize",
            json!({"protocolVersion": "2025-06-18", "capabilities": {},
                "clientInfo": {"name": "test", "version": "1"}}),
        );
        assert!(init["capabilities"]["tools"].is_object(), "{init}");
        writeln!(
            c.to,
            "{}",
            json!({"jsonrpc": "2.0", "method": "notifications/initialized"})
        )
        .expect("write");
        c
    }

    pub fn request(&mut self, method: &str, params: Value) -> Value {
        let id = self.next;
        self.next += 1;
        let msg = json!({"jsonrpc": "2.0", "id": id, "method": method, "params": params});
        writeln!(self.to, "{msg}").expect("write");
        let mut line = String::new();
        self.from.read_line(&mut line).expect("answer");
        let v: Value = serde_json::from_str(&line).expect("one JSON answer per line");
        assert_eq!(v["id"], json!(id));
        assert!(v.get("error").is_none(), "{v}");
        v["result"].clone()
    }

    pub fn raw(&mut self, tool: &str, args: Value) -> Value {
        self.request("tools/call", json!({"name": tool, "arguments": args}))
    }

    /// Calls a tool that must succeed; its JSON answer.
    pub fn ok(&mut self, tool: &str, args: Value) -> Value {
        let r = self.raw(tool, args);
        assert!(r.get("isError").is_none(), "{tool}: {r}");
        serde_json::from_str(r["content"][0]["text"].as_str().expect("text")).expect("JSON text")
    }

    /// Calls a tool that must refuse; its message.
    pub fn err(&mut self, tool: &str, args: Value) -> String {
        let r = self.raw(tool, args);
        assert_eq!(r["isError"], json!(true), "{tool} should refuse: {r}");
        r["content"][0]["text"].as_str().expect("text").to_string()
    }
}

impl Drop for Client {
    fn drop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
    }
}

pub fn repo() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("../..")
}

pub fn temp(name: &str) -> PathBuf {
    let d = std::env::temp_dir().join(format!("nivo_map_mcp_{name}_{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&d);
    std::fs::create_dir_all(&d).expect("temp folder");
    d
}
