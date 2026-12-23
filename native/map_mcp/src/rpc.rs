//! MCP transport: JSON-RPC 2.0, one message per line on stdin/stdout (MCP "stdio").
//! Only the tool capability is offered; logs go to stderr.

use crate::session::Session;
use crate::tools;
use serde_json::{Value, json};
use std::io::{BufRead, Write};

pub const PROTOCOL: &str = "2025-06-18";

pub fn serve(s: &mut Session, input: impl BufRead, mut output: impl Write) {
    for line in input.lines() {
        let Ok(line) = line else {
            break;
        };
        if line.trim().is_empty() {
            continue;
        }
        let reply = match serde_json::from_str::<Value>(&line) {
            Ok(msg) => handle(s, &msg),
            Err(e) => Some(error(Value::Null, -32700, &format!("parse error: {e}"))),
        };
        if let Some(r) = reply {
            let _ = writeln!(output, "{r}");
            let _ = output.flush();
        }
    }
}

/// Answer to one message; None for notifications.
pub fn handle(s: &mut Session, msg: &Value) -> Option<Value> {
    let id = msg.get("id").cloned();
    let method = msg.get("method").and_then(Value::as_str).unwrap_or("");
    let params = msg.get("params").cloned().unwrap_or(json!({}));
    let id = id?;
    let result = match method {
        "initialize" => {
            let who = params["clientInfo"]["name"].as_str().unwrap_or("");
            if let Ok(mut c) = s.live.client.lock() {
                *c = who.chars().take(40).collect();
            }
            let ver = params
                .get("protocolVersion")
                .and_then(Value::as_str)
                .unwrap_or(PROTOCOL);
            Ok(json!({
                "protocolVersion": ver,
                "capabilities": {"tools": {"listChanged": false}},
                "serverInfo": {"name": "nivo-map-mcp", "version": env!("CARGO_PKG_VERSION")},
                "instructions": tools::INSTRUCTIONS,
            }))
        }
        "ping" => Ok(json!({})),
        "tools/list" => Ok(json!({"tools": tools::list()})),
        "tools/call" => {
            let name = params.get("name").and_then(Value::as_str).unwrap_or("");
            let args = params.get("arguments").cloned().unwrap_or(json!({}));
            Ok(tools::call(s, name, &args))
        }
        _ => Err((-32601, format!("method not found: {method}"))),
    };
    Some(match result {
        Ok(r) => json!({"jsonrpc": "2.0", "id": id, "result": r}),
        Err((code, m)) => error(id, code, &m),
    })
}

fn error(id: Value, code: i64, message: &str) -> Value {
    json!({"jsonrpc": "2.0", "id": id, "error": {"code": code, "message": message}})
}
