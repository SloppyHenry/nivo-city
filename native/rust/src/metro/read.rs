//! Small helpers for reading map values with German messages.

use serde_json::Value;
use std::collections::HashSet;

/// Largest number a map may hold (like `MapData.LIMIT`).
pub const LIMIT: f64 = 20_000.0;
const MAX_TEXT: usize = 200;
const MAX_ERRORS: usize = 20;

#[derive(Default)]
pub struct Reader {
    errors: Vec<String>,
}

impl Reader {
    pub fn err(&mut self, text: String) {
        if self.errors.len() < MAX_ERRORS {
            self.errors.push(text);
        }
    }

    /// All readable entries of list `key`; broken ones leave a message.
    pub fn items<T>(
        &mut self,
        v: &Value,
        key: &str,
        most: usize,
        one: impl Fn(&Value) -> Result<T, String>,
    ) -> Vec<T> {
        let all = match list(v, key, most) {
            Ok(l) => l,
            Err(e) => {
                self.err(format!("ubahn.{e}"));
                return Vec::new();
            }
        };
        let mut out = Vec::with_capacity(all.len());
        for (i, e) in all.iter().enumerate() {
            match one(e) {
                Ok(t) => out.push(t),
                Err(text) => self.err(format!("ubahn.{key}[{i}]: {text}")),
            }
        }
        out
    }

    pub fn unique(&mut self, key: &str, ids: impl Iterator<Item = u32>) {
        let mut seen = HashSet::new();
        for id in ids {
            if !seen.insert(id) {
                self.err(format!("ubahn.{key}: doppelte id {id}"));
            }
        }
    }

    pub fn done<T>(self, value: T) -> Result<T, Vec<String>> {
        if self.errors.is_empty() {
            Ok(value)
        } else {
            Err(self.errors)
        }
    }
}

pub fn list<'a>(v: &'a Value, key: &str, most: usize) -> Result<&'a [Value], String> {
    match v.get(key).and_then(Value::as_array) {
        Some(l) if l.len() <= most => Ok(l),
        _ => Err(format!("{key}: Liste erwartet (höchstens {most})")),
    }
}

pub fn number(v: &Value, key: &str) -> Result<f64, String> {
    v.get(key)
        .and_then(Value::as_f64)
        .filter(|n| n.abs() <= LIMIT)
        .ok_or_else(|| format!("{key}: keine Zahl im erlaubten Bereich"))
}

pub fn text(v: &Value, key: &str) -> Result<String, String> {
    v.get(key)
        .and_then(Value::as_str)
        .filter(|t| t.chars().count() <= MAX_TEXT)
        .map(str::to_owned)
        .ok_or_else(|| format!("{key}: kein gültiger Text"))
}
